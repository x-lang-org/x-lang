/* xllvm driver: xllvm compile <file.x> [-o prog] [options]
 *
 * Pipeline (the only backend is LLVM):
 *   .x source (+ imported xlib modules) -> C23 lexer/parser -> typed AST
 *             -> MLIR op tree (func/arith/memref/vector/cf/llvm dialects)
 *             -> .mlir text --(optional real mlir-opt)--> .ll
 *             -> LLVM IR text (.ll)
 *             -> clang / zig cc (LLVM) + C23 runtime -> executable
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

static const char *find_runtime_c(const char *argv0) {
    static char exe_dir[1024];
    const char *candidates[6];
    int n = 0;
    const char *env = getenv("XLLVM_RUNTIME_C");
    if (env && env[0]) return env;
    candidates[n++] = "runtime/runtime.c";
    candidates[n++] = "xllvm/runtime/runtime.c";
    const char *slash = strrchr(argv0, '/');
    const char *bslash = strrchr(argv0, '\\');
    if (bslash && (!slash || bslash > slash)) slash = bslash;
    if (slash) {
        size_t len = (size_t)(slash - argv0);
        if (len >= sizeof(exe_dir)) len = sizeof(exe_dir) - 1;
        memcpy(exe_dir, argv0, len); exe_dir[len] = '\0';
        static char cand1[1200], cand2[1200];
        snprintf(cand1, sizeof(cand1), "%s/runtime/runtime.c", exe_dir);
        candidates[n++] = cand1;
        snprintf(cand2, sizeof(cand2), "%s/../runtime/runtime.c", exe_dir);
        candidates[n++] = cand2;
    }
    for (int i = 0; i < n; i++)
        if (file_exists(candidates[i])) return candidates[i];
    return NULL;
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
        "  --no-link            stop after emitting LLVM IR (frontend check)\n"
        "  --keep-temp          keep intermediate runtime object file\n");
    return 2;
}

int main(int argc, char **argv) {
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
    for (int i = 3; i < argc; i++) {
        if (strcmp(argv[i], "-o") == 0 && i + 1 < argc) output = argv[++i];
        else if (strcmp(argv[i], "--emit-mlir") == 0 && i + 1 < argc) emit_mlir = argv[++i];
        else if (strcmp(argv[i], "--emit-llvm") == 0 && i + 1 < argc) emit_llvm = argv[++i];
        else if (strcmp(argv[i], "--mlir-opt") == 0 && i + 1 < argc) mlir_opt = argv[++i];
        else if (strcmp(argv[i], "--cc") == 0 && i + 1 < argc) cc = argv[++i];
        else if (strcmp(argv[i], "--no-link") == 0) no_link = true;
        else if (strcmp(argv[i], "--keep-temp") == 0) keep_temp = true;
        else { fprintf(stderr, "xllvm: unknown option '%s'\n", argv[i]); return usage(); }
    }
    if (!output) output = default_output_name(input);
    char mlir_auto[1024], ll_auto[1024], obj_auto[1024];
    if (!emit_mlir) {
        snprintf(mlir_auto, sizeof(mlir_auto), "%s.mlir", output);
        emit_mlir = mlir_auto;
    }
    if (!emit_llvm) {
        snprintf(ll_auto, sizeof(ll_auto), "%s.ll", output);
        emit_llvm = ll_auto;
    }
    snprintf(obj_auto, sizeof(obj_auto), "%s.runtime.o", output);

    /* load the main module and its library imports */
    char *base_dir = dir_of(input);
    ModList mods; memset(&mods, 0, sizeof(mods));
    StrList seen; memset(&seen, 0, sizeof(seen));
    if (!load_module(input, base_dir, &mods, &seen)) {
        free(base_dir);
        return 1;
    }
    Program *prog = merge_modules(&mods);

    if (!prog->has_user_main && prog->top_level->stmt_count == 0) {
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
    if (!xllvm_mlir_build(prog, &sema, &builder)) {
        fprintf(stderr, "xllvm: MLIR generation failed\n");
        xllvm_mlir_builder_free(&builder);
        xllvm_sema_free(&sema);
        return 1;
    }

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

    if (no_link) {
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

    const char *runtime_c = find_runtime_c(argv[0]);
    if (!runtime_c) {
        fprintf(stderr, "xllvm: cannot find runtime/runtime.c (set XLLVM_RUNTIME_C)\n");
        return 1;
    }

    {
        StrBuf cmd; sb_init(&cmd);
        sb_puts(&cmd, chosen);
        if (llvm_driver) sb_puts(&cmd, " -O2 -ffp-contract=off");
        sb_puts(&cmd, " -c ");
        shell_quote(&cmd, runtime_c);
        sb_puts(&cmd, " -o ");
        shell_quote(&cmd, obj_auto);
        int rc = run_command(&cmd);
        sb_free(&cmd);
        if (rc != 0) { fprintf(stderr, "xllvm: runtime compilation failed\n"); return 1; }
    }
    {
        StrBuf cmd; sb_init(&cmd);
        sb_puts(&cmd, chosen);
        sb_putc(&cmd, ' ');
        if (llvm_driver) sb_puts(&cmd, "-O2 -ffp-contract=off ");
        shell_quote(&cmd, emit_llvm);
        sb_putc(&cmd, ' ');
        shell_quote(&cmd, obj_auto);
        sb_puts(&cmd, " -o ");
        shell_quote(&cmd, output);
#ifndef _WIN32
        sb_puts(&cmd, " -lm");
#endif
        int rc = run_command(&cmd);
        sb_free(&cmd);
        if (!keep_temp) remove(obj_auto);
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
