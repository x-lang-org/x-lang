/* xllvm driver: xllvm compile <file.x> [-o prog] [options]
 *
 * Pipeline (the only backend is LLVM):
 *   .x source (+ imported xlib modules) -> C23 lexer/parser -> typed AST
 *             -> MLIR op tree (func/arith/memref/vector/cf/llvm dialects)
 *             -> .mlir text --(optional real mlir-opt)--> .ll
 *             -> LLVM IR text (.ll)
 *             -> clang / zig cc (LLVM) + libx -> executable
 */

#include "xllvm/ast.h"
#include "xllvm/lexer.h"
#include "xllvm/mlir.h"
#include "xllvm/mlir_glue.h"
#include "xllvm/sema.h"

#include <stdio.h>
#include <stdlib.h>
#include <string.h>

static char *read_file(const char *path) {
    FILE *f = fopen(path, "rb");
    if (!f) return NULL;
    fseek(f, 0, SEEK_END);
    long n = ftell(f);
    fseek(f, 0, SEEK_SET);
    char *buf = (char *)malloc((size_t)n + 1);
    if (!buf) { fclose(f); return NULL; }
    if (fread(buf, 1, (size_t)n, f) != (size_t)n) { fclose(f); free(buf); return NULL; }
    buf[n] = '\0';
    fclose(f);
    return buf;
}

static int write_file(const char *path, const char *text) {
    FILE *f = fopen(path, "wb");
    if (!f) return 0;
    fputs(text, f);
    fclose(f);
    return 1;
}

static void shell_quote(StrBuf *sb, const char *s) {
    sb_putc(sb, '"');
    for (const char *p = s; *p; p++) {
        if (*p == '"') sb_puts(sb, "\\\"");
        else sb_putc(sb, *p);
    }
    sb_putc(sb, '"');
}

static int run_command(StrBuf *cmd) {
    fprintf(stderr, "+ %s\n", cmd->buf);
    return system(cmd->buf);
}

static bool file_exists(const char *path) {
    FILE *f = fopen(path, "rb");
    if (f) { fclose(f); return true; }
    return false;
}

static char *dir_of(const char *path) {
    const char *s1 = strrchr(path, '/');
    const char *s2 = strrchr(path, '\\');
    if (s2 && (!s1 || s2 > s1)) s1 = s2;
    if (!s1) return xstrdup(".");
    return xstrndup(path, (size_t)(s1 - path));
}

/* Try to pick an LLVM-backed C driver: --cc, $XLLVM_CC, clang, zig cc. */
static bool driver_works(const char *cc_prefix) {
    StrBuf cmd; sb_init(&cmd);
    sb_puts(&cmd, cc_prefix);
    sb_puts(&cmd, " --version >");
#ifdef _WIN32
    sb_puts(&cmd, "NUL 2>&1");
#else
    sb_puts(&cmd, "/dev/null 2>&1");
#endif
    int rc = system(cmd.buf);
    sb_free(&cmd);
    return rc == 0;
}

static const char *default_output_name(const char *input) {
    static char buf[1024];
    const char *base = input;
    const char *s1 = strrchr(input, '/');
    const char *s2 = strrchr(input, '\\');
    if (s2 && (!s1 || s2 > s1)) s1 = s2;
    if (s1) base = s1 + 1;
    snprintf(buf, sizeof(buf), "%s", base);
    char *dot = strrchr(buf, '.');
    if (dot) *dot = '\0';
    return buf;
}

/* ---------- module loading ---------- */

typedef struct {
    Program **items;
    size_t count, cap;
} ModList;

typedef struct {
    char **items;
    size_t count, cap;
} StrList;

static bool strlist_has(StrList *l, const char *s) {
    for (size_t i = 0; i < l->count; i++)
        if (strcmp(l->items[i], s) == 0) return true;
    return false;
}

static void strlist_add(StrList *l, const char *s) {
    if (l->count == l->cap) {
        l->cap = l->cap ? l->cap * 2 : 8;
        l->items = (char **)realloc(l->items, l->cap * sizeof(char *));
    }
    l->items[l->count++] = xstrdup(s);
}

static void modlist_add(ModList *l, Program *p) {
    if (l->count == l->cap) {
        l->cap = l->cap ? l->cap * 2 : 8;
        l->items = (Program **)realloc(l->items, l->cap * sizeof(Program *));
    }
    l->items[l->count++] = p;
}

static Program *parse_file(const char *path) {
    char *source = read_file(path);
    if (!source) return NULL;
    TokenStream ts;
    if (!xllvm_lex(source, path, &ts)) { free(source); return NULL; }
    Program *prog = xllvm_parse(&ts);
    xllvm_tokens_free(&ts);
    free(source);
    return prog;
}

/* ---------- standard-library loading ---------- */

/* Packages listed in library/stdlib/xllvm_manifest.txt are real X sources;
 * every other `std.*` import keeps the historical builtin behaviour. */
static bool stdlib_manifest_has(const char *root, const char *pkg) {
    StrBuf path; sb_init(&path);
    sb_puts(&path, root);
    sb_puts(&path, "/xllvm_manifest.txt");
    char *text = read_file(path.buf);
    sb_free(&path);
    if (!text) return false;
    bool found = false;
    for (char *line = text; line && *line;) {
        char *end = strchr(line, '\n');
        if (end) *end = '\0';
        char *s = line;
        while (*s == ' ' || *s == '\t' || *s == '\r') s++;
        char *e = s + strlen(s);
        while (e > s && (e[-1] == ' ' || e[-1] == '\t' || e[-1] == '\r')) *--e = '\0';
        if (*s && *s != '#' && strcmp(s, pkg) == 0) found = true;
        line = end ? end + 1 : NULL;
    }
    free(text);
    return found;
}

/* argv[0] of this process, used to locate library/stdlib next to the tool. */
static const char *g_self_path;

static bool root_has_manifest(const char *root) {
    StrBuf m; sb_init(&m);
    sb_puts(&m, root);
    sb_puts(&m, "/xllvm_manifest.txt");
    bool ok = file_exists(m.buf);
    sb_free(&m);
    return ok;
}

/* First candidate root that actually holds a manifest (directories cannot be
 * probed with fopen, so the manifest file stands in for the directory). */
static bool find_stdlib_root(char *out, size_t out_size) {
    static const char *roots[] = { "library/stdlib", "../library/stdlib", "../../library/stdlib" };
    const char *env = getenv("XLLVM_STDLIB_DIR");
    if (env && *env) {
        StrBuf m; sb_init(&m);
        sb_puts(&m, env);
        sb_puts(&m, "/xllvm_manifest.txt");
        bool ok = file_exists(m.buf);
        sb_free(&m);
        if (ok) { snprintf(out, out_size, "%s", env); return true; }
    }
    for (size_t i = 0; i < sizeof(roots) / sizeof(roots[0]); i++) {
        if (root_has_manifest(roots[i])) { snprintf(out, out_size, "%s", roots[i]); return true; }
    }
    /* Repository layout relative to the driver binary: xllvm/bazel-bin/xllvm
     * -> ../../library/stdlib, xllvm/xllvm -> ../library/stdlib. */
    if (g_self_path && *g_self_path) {
        static const char *rel[] = { "/../../library/stdlib", "/../library/stdlib",
                                     "/library/stdlib" };
        char *dir = dir_of(g_self_path);
        for (size_t i = 0; i < sizeof(rel) / sizeof(rel[0]); i++) {
            StrBuf cand; sb_init(&cand);
            sb_puts(&cand, dir);
            sb_puts(&cand, rel[i]);
            if (root_has_manifest(cand.buf)) {
                snprintf(out, out_size, "%s", cand.buf);
                sb_free(&cand);
                free(dir);
                return true;
            }
            sb_free(&cand);
        }
        free(dir);
    }
    return false;
}

/* `std.a.b` -> <root>/a/b.x when `a.b` is listed in the manifest.
 * Returns the path in `out`; false when the import stays a builtin. */
static bool resolve_stdlib_import(const char *imp, char *out, size_t out_size) {
    if (strncmp(imp, "std.", 4) != 0) return false;
    const char *pkg = imp + 4;
    if (!*pkg) return false;
    char root[2048];
    if (!find_stdlib_root(root, sizeof(root))) return false;
    if (!stdlib_manifest_has(root, pkg)) return false;
    StrBuf rel; sb_init(&rel);
    for (const char *p = pkg; *p; p++) sb_putc(&rel, *p == '.' ? '/' : *p);
    sb_puts(&rel, ".x");
    snprintf(out, out_size, "%s/%s", root, rel.buf);
    sb_free(&rel);
    return file_exists(out);
}

/* Register `std.a.b` as the package name its sources are qualified with:
 * `strings` for std.strings, `utf8` for std.unicode.utf8. */
static void register_stdlib_package(const char *imp) {
    if (strncmp(imp, "std.", 4) != 0) return;
    const char *pkg = imp + 4;
    const char *dot = strrchr(pkg, '.');
    xllvm_stdlib_add_package(dot ? dot + 1 : pkg);
}

/* Parse `path` and every non-std import it names, dependencies first. */
static bool load_module(const char *path, const char *base_dir, ModList *list,
                        StrList *seen) {
    if (strlist_has(seen, path)) return true;
    strlist_add(seen, path);

    Program *prog = parse_file(path);
    if (!prog) {
        fprintf(stderr, "xllvm: cannot parse %s\n", path);
        return false;
    }
    for (size_t i = 0; i < prog->import_count; i++) {
        const char *imp = prog->imports[i];
        char stdlib_path[2048];
        if (resolve_stdlib_import(imp, stdlib_path, sizeof(stdlib_path))) {
            register_stdlib_package(imp);
            char *std_base = dir_of(stdlib_path);
            bool ok = load_module(stdlib_path, std_base, list, seen);
            free(std_base);
            if (!ok) return false;
            continue;
        }
        if (strncmp(imp, "std.", 4) == 0) continue; /* prelude/runtime builtins */
        StrBuf rel; sb_init(&rel);
        for (const char *p = imp; *p; p++) sb_putc(&rel, *p == '.' ? '/' : *p);
        sb_puts(&rel, ".x");

        char cand1[2048], cand2[2048];
        snprintf(cand1, sizeof(cand1), "%s/%s", base_dir, rel.buf);
        snprintf(cand2, sizeof(cand2), "%s", rel.buf);
        const char *found = file_exists(cand1) ? cand1 : file_exists(cand2) ? cand2 : NULL;
        if (!found) {
            fprintf(stderr, "xllvm: cannot resolve import '%s' (looked for %s)\n", imp, cand1);
            sb_free(&rel);
            return false;
        }
        if (!load_module(found, base_dir, list, seen)) { sb_free(&rel); return false; }
        sb_free(&rel);
    }
    modlist_add(list, prog);
    return true;
}

static void append_top_level(Program *combined, Program *mod) {
    if (!mod->top_level || mod->top_level->stmt_count == 0) return;
    Stmt *dst = combined->top_level;
    size_t old = dst->stmt_count;
    size_t add = mod->top_level->stmt_count;
    dst->stmts = (Stmt **)realloc(dst->stmts, (old + add) * sizeof(Stmt *));
    for (size_t i = 0; i < add; i++) dst->stmts[old + i] = mod->top_level->stmts[i];
    dst->stmt_count = old + add;
}

static Program *merge_modules(ModList *list) {
    Program *p = (Program *)calloc(1, sizeof(Program));
    p->top_level = xllvm_stmt_new(ST_BLOCK, 1);
    for (size_t m = 0; m < list->count; m++) {
        Program *mod = list->items[m];
        for (size_t i = 0; i < mod->const_count; i++) {
            p->consts = (ConstDecl *)realloc(p->consts, (p->const_count + 1) * sizeof(ConstDecl));
            p->consts[p->const_count++] = mod->consts[i];
        }
        for (size_t i = 0; i < mod->extern_count; i++) {
            p->externs = (ExternDecl *)realloc(p->externs, (p->extern_count + 1) * sizeof(ExternDecl));
            p->externs[p->extern_count++] = mod->externs[i];
        }
        for (size_t i = 0; i < mod->class_count; i++) {
            p->classes = (ClassDecl *)realloc(p->classes, (p->class_count + 1) * sizeof(ClassDecl));
            p->classes[p->class_count++] = mod->classes[i];
        }
        for (size_t i = 0; i < mod->enum_count; i++) {
            p->enums = (EnumDecl *)realloc(p->enums, (p->enum_count + 1) * sizeof(EnumDecl));
            p->enums[p->enum_count++] = mod->enums[i];
        }
        for (size_t i = 0; i < mod->function_count; i++) {
            p->functions = (FnDecl *)realloc(p->functions, (p->function_count + 1) * sizeof(FnDecl));
            p->functions[p->function_count++] = mod->functions[i];
        }
        for (size_t i = 0; i < mod->import_count; i++) {
            p->imports = (char **)realloc(p->imports, (p->import_count + 1) * sizeof(char *));
            p->imports[p->import_count++] = mod->imports[i];
        }
        append_top_level(p, mod);
        if (mod->has_user_main) p->has_user_main = true;
    }
    return p;
}

static bool library_has_entry_code(const Program *prog) {
    if (prog->has_user_main) return true;
    for (size_t i = 0; i < prog->top_level->stmt_count; i++) {
        const Stmt *statement = prog->top_level->stmts[i];
        if (statement->kind != ST_LET || statement->value) return true;
    }
    return false;
}

static bool emit_libx(const char *executable, const char *output) {
    const char *root = getenv("XLLVM_LIBX_DIR");
    char *exe_dir = dir_of(executable);
    const char *roots[] = { root, "library/libx", "../library/libx", exe_dir };
    Program *prog = NULL;
    for (size_t i = root && *root ? 0 : 1; i < (root && *root ? 1 : 4); i++) {
        StrBuf path; sb_init(&path);
        sb_puts(&path, roots[i]);
        if (i == 3) sb_puts(&path, "/../../library/libx");
        sb_puts(&path, "/libx.x");
        if (file_exists(path.buf)) {
            ModList mods = {0};
            StrList seen = {0};
            char *base = dir_of(path.buf);
#if defined(_WIN32)
            const char *clock_file = "/clock_windows.x";
#elif defined(__APPLE__)
            const char *clock_file = "/clock_macos.x";
#else
            const char *clock_file = "/clock_linux.x";
#endif
            StrBuf clock; sb_init(&clock);
            sb_puts(&clock, base);
            sb_puts(&clock, clock_file);
            if (load_module(path.buf, base, &mods, &seen) &&
                load_module(clock.buf, base, &mods, &seen))
                prog = merge_modules(&mods);
            sb_free(&clock);
            free(base);
            sb_free(&path);
            break;
        }
        sb_free(&path);
    }
    free(exe_dir);
    if (!prog) {
        fprintf(stderr, "xllvm: cannot load libx sources (set XLLVM_LIBX_DIR)\n");
        return false;
    }

    if (library_has_entry_code(prog)) {
        fprintf(stderr, "xllvm: libx requires explicit initialization functions\n");
        return false;
    }
    SemaResult sema;
    if (!xllvm_sema(prog, "libx", &sema)) {
        xllvm_sema_free(&sema);
        return false;
    }
    MlirBuilder builder;
    bool ok = xllvm_mlir_build(prog, &sema, true, &builder);
    if (ok) {
        char *ir = xllvm_mlir_lower_llvm(&builder);
        ok = write_file(output, ir);
        if (!ok) fprintf(stderr, "xllvm: cannot write %s\n", output);
        free(ir);
    }
    xllvm_mlir_builder_free(&builder);
    xllvm_sema_free(&sema);
    return ok;
}

static int usage(void) {
    fprintf(stderr,
        "xllvm 0.2.0 - X compiler (C23 frontend, MLIR middle layer, LLVM backend)\n\n"
        "usage:\n"
        "  xllvm compile <file.x> [-o <prog>] [options]\n"
        "  xllvm --version\n\n"
        "options:\n"
        "  -o <prog>            output executable (default: source basename)\n"
        "  --emit-mlir <path>   write MLIR text (.mlir) to path\n"
        "  --emit-llvm <path>   write LLVM IR (.ll) to path\n"
        "  --mlir-opt <path>    lower .mlir with a real mlir-opt binary\n"
        "  --cc <cmd>           LLVM C driver to use (clang, zig cc, ...)\n"
        "  --emit-library      emit LLVM IR for library modules without entry code\n"
        "  --library-export <name>  export only named routines (repeatable)\n"
        "  --no-link            stop after emitting LLVM IR (frontend check)\n"
        "  --keep-temp          keep intermediate libx LLVM IR\n");
    return 2;
}

int main(int argc, char **argv) {
    g_self_path = argv[0];
    if (argc >= 2 && strcmp(argv[1], "--version") == 0) {
        printf("xllvm 0.2.0 (C23 frontend, MLIR, LLVM backend)\n");
        return 0;
    }
    if (argc < 3 || strcmp(argv[1], "compile") != 0) return usage();

    const char *input = argv[2];
    const char *output = NULL;
    const char *emit_mlir = NULL;
    const char *emit_llvm = NULL;
    const char *mlir_opt = NULL;
    const char *cc = NULL;
    bool keep_temp = false;
    bool no_link = false;
    bool library = false;
    const char **exports = (const char **)calloc((size_t)argc, sizeof(*exports));
    size_t export_count = 0;
    for (int i = 3; i < argc; i++) {
        if (strcmp(argv[i], "-o") == 0 && i + 1 < argc) output = argv[++i];
        else if (strcmp(argv[i], "--emit-mlir") == 0 && i + 1 < argc) emit_mlir = argv[++i];
        else if (strcmp(argv[i], "--emit-llvm") == 0 && i + 1 < argc) emit_llvm = argv[++i];
        else if (strcmp(argv[i], "--mlir-opt") == 0 && i + 1 < argc) mlir_opt = argv[++i];
        else if (strcmp(argv[i], "--cc") == 0 && i + 1 < argc) cc = argv[++i];
        else if (strcmp(argv[i], "--emit-library") == 0) library = true;
        else if (strcmp(argv[i], "--library-export") == 0 && i + 1 < argc) exports[export_count++] = argv[++i];
        else if (strcmp(argv[i], "--no-link") == 0) no_link = true;
        else if (strcmp(argv[i], "--keep-temp") == 0) keep_temp = true;
        else { fprintf(stderr, "xllvm: unknown option '%s'\n", argv[i]); return usage(); }
    }
    if (export_count && (!library || mlir_opt)) {
        fprintf(stderr, "xllvm: --library-export requires --emit-library and built-in LLVM lowering\n");
        free(exports);
        return 2;
    }
    if (!output) output = default_output_name(input);
    char mlir_auto[1024], ll_auto[1024];
    if (!emit_mlir) {
        snprintf(mlir_auto, sizeof(mlir_auto), "%s.mlir", output);
        emit_mlir = mlir_auto;
    }
    if (!emit_llvm) {
        snprintf(ll_auto, sizeof(ll_auto), "%s.ll", output);
        emit_llvm = ll_auto;
    }

    /* load the main module and its library imports */
    char *base_dir = dir_of(input);
    ModList mods; memset(&mods, 0, sizeof(mods));
    StrList seen; memset(&seen, 0, sizeof(seen));
    if (!load_module(input, base_dir, &mods, &seen)) {
        free(base_dir);
        return 1;
    }
    Program *prog = merge_modules(&mods);

    if (library && library_has_entry_code(prog)) {
        fprintf(stderr, "xllvm: library modules require explicit initialization functions\n");
        free(base_dir);
        return 1;
    }
    if (!library && !prog->has_user_main && prog->top_level->stmt_count == 0) {
        fprintf(stderr, "xllvm: %s has no top-level statements and no main\n", input);
        return 1;
    }

    SemaResult sema;
    if (!xllvm_sema(prog, input, &sema)) {
        fprintf(stderr, "xllvm: type checking failed\n");
        xllvm_sema_free(&sema);
        return 1;
    }

    MlirBuilder builder;
    if (!xllvm_mlir_build(prog, &sema, library, &builder)) {
        fprintf(stderr, "xllvm: MLIR generation failed\n");
        xllvm_mlir_builder_free(&builder);
        xllvm_sema_free(&sema);
        return 1;
    }

    if (export_count) {
        for (size_t i = 0; i < builder.func_count; i++) builder.funcs[i].internal_linkage = true;
        for (size_t j = 0; j < export_count; j++) {
            bool found = false;
            for (size_t i = 0; i < builder.func_count; i++) {
                if (strcmp(builder.funcs[i].name, exports[j]) == 0) {
                    builder.funcs[i].internal_linkage = false;
                    found = true;
                    break;
                }
            }
            if (!found) {
                fprintf(stderr, "xllvm: undefined library export '%s'\n", exports[j]);
                free(exports);
                xllvm_mlir_builder_free(&builder);
                xllvm_sema_free(&sema);
                free(base_dir);
                return 1;
            }
        }
    }
    free(exports);
    char *mlir_text = xllvm_mlir_print(&builder);
    if (!write_file(emit_mlir, mlir_text)) {
        fprintf(stderr, "xllvm: cannot write %s\n", emit_mlir);
        free(mlir_text);
        xllvm_mlir_builder_free(&builder);
        xllvm_sema_free(&sema);
        return 1;
    }
    fprintf(stderr, "xllvm: wrote MLIR  -> %s\n", emit_mlir);

    char err[512] = "";
    bool used_mlir_opt = false;
    if (mlir_opt) {
        if (xllvm_mlir_opt_lower(emit_mlir, emit_llvm, mlir_opt, err, sizeof(err))) {
            used_mlir_opt = true;
            fprintf(stderr, "xllvm: lowered with mlir-opt -> %s\n", emit_llvm);
        } else {
            fprintf(stderr, "xllvm: mlir-opt lowering failed: %s\n", err);
            fprintf(stderr, "xllvm: falling back to built-in MLIR->LLVM lowering\n");
        }
    }
    if (!used_mlir_opt) {
        char *ll_text = xllvm_mlir_lower_llvm(&builder);
        if (!write_file(emit_llvm, ll_text)) {
            fprintf(stderr, "xllvm: cannot write %s\n", emit_llvm);
            free(ll_text); free(mlir_text);
            xllvm_mlir_builder_free(&builder);
            xllvm_sema_free(&sema);
            return 1;
        }
        free(ll_text);
        fprintf(stderr, "xllvm: wrote LLVM  -> %s\n", emit_llvm);
    }
    free(mlir_text);
    xllvm_mlir_builder_free(&builder);
    xllvm_sema_free(&sema);

    if (no_link || library) {
        printf("xllvm: emitted %s (no link)\n", emit_llvm);
        free(base_dir);
        return 0;
    }

    /* pick driver */
    const char *env_cc = getenv("XLLVM_CC");
    const char *chosen = NULL;
    if (cc) chosen = cc;
    else if (env_cc && env_cc[0]) chosen = env_cc;
    else if (driver_works("clang")) chosen = "clang";
    else if (driver_works("zig cc")) chosen = "zig cc";
    else if (driver_works("gcc")) chosen = "gcc";
    if (!chosen) {
        fprintf(stderr, "xllvm: no LLVM C driver found (install clang or zig, or pass --cc)\n");
        return 1;
    }
    bool llvm_driver = strstr(chosen, "clang") != NULL || strstr(chosen, "zig") != NULL;

    StrBuf libx_ir; sb_init(&libx_ir);
    sb_puts(&libx_ir, output);
    sb_puts(&libx_ir, ".libx.ll");
    if (!emit_libx(argv[0], libx_ir.buf)) {
        sb_free(&libx_ir);
        return 1;
    }
    {
        StrBuf cmd; sb_init(&cmd);
        sb_puts(&cmd, chosen);
        sb_putc(&cmd, ' ');
        if (llvm_driver) sb_puts(&cmd, "-O2 -ffp-contract=off ");
        shell_quote(&cmd, emit_llvm);
        sb_putc(&cmd, ' ');
        shell_quote(&cmd, libx_ir.buf);
        sb_puts(&cmd, " -o ");
        shell_quote(&cmd, output);
#ifndef _WIN32
        sb_puts(&cmd, " -lm");
#endif
        int rc = run_command(&cmd);
        sb_free(&cmd);
        if (!keep_temp) remove(libx_ir.buf);
        sb_free(&libx_ir);
        if (rc != 0) {
            fprintf(stderr, "xllvm: LLVM link failed (driver: %s)\n", chosen);
            return 1;
        }
    }
    printf("xllvm: built %s (MLIR: %s, LLVM IR: %s, driver: %s)\n",
           output, emit_mlir, emit_llvm, chosen);
    free(base_dir);
    return 0;
}
