// X stage1 self-hosting compiler: stdlib loader selftest body (template)
//
// Assertions for the flat bundle compiled into tests/stdlib_loader_selftest.x
// by tools/stdlib_loader_generate_selftest.py.  The body has no module
// declaration and no imports; it relies on the bundle banner importing
// errors, filesystem, floattext, lists, maps, os, path, strings and testing
// and on the flat stage1_ / stage1_parser_ / stage1_stdlib_loader_ names.
//
// Run from the repository root (no X_STDLIB required):
//   ./compiler/_build/default/bin/x.exe run compiler/stage1/tests/stdlib_loader_selftest.x

function sl_join_strings(items: [string], separator: string) -> string {
    let mutable out = new_string_builder()
    let mutable i = 0
    while i < items.length() {
        if i > 0 then {
            out.append(separator)
        }
        out.append(items[i])
        i += 1
    }
    return out.to_string()
}

function sl_contains_string(items: [string], value: string) -> boolean {
    let mutable i = 0
    while i < items.length() {
        if items[i] == value then {
            return true
        }
        i += 1
    }
    return false
}

function sl_parse_root(label: string, source: string) -> Stage1AstProgram {
    when stage1_parser_parse(source) is {
        Result.ok(value: program) => { return program }
        Result.error(problem: e) => {
            testing.fail(label + ": root parse failed: " + e.message)
        }
    }
    return Stage1AstProgram(
        module_name: Option.none,
        declarations: [],
        module_imports: [],
        constant_modules: [],
        decl_exports: [],
        module_exports: [],
        module_symbols: [])
}

function sl_load_ok(label: string, source: string) -> Stage1AstProgram {
    let program = sl_parse_root(label, source)
    when stage1_stdlib_loader_load_imports_result(program) is {
        Result.ok(value: loaded) => { return loaded }
        Result.error(problem: e) => {
            testing.fail(label + ": expected load to succeed but got "
                + string(e.line) + ":" + string(e.column) + ": " + e.message)
        }
    }
    return program
}

function sl_load_error(label: string, source: string) -> Stage1StdlibLoaderError {
    let program = sl_parse_root(label, source)
    when stage1_stdlib_loader_load_imports_result(program) is {
        Result.ok(value: _loaded) => {
            testing.fail(label + ": expected load to fail but it succeeded")
        }
        Result.error(problem: e) => { return e }
    }
    return Stage1StdlibLoaderError(message: "", line: 0, column: 0, offset: 0)
}

function sl_expect_error_contains(label: string, source: string, needle: string) -> Stage1StdlibLoaderError {
    let e = sl_load_error(label, source)
    testing.is_true(strings.contains(e.message, needle),
        label + ": error message `" + e.message + "` should contain `" + needle + "`")
    return e
}

function sl_write_file(file_path: string, content: string) {
    let parent = path.directory_name(file_path)
    when filesystem.create_directories(parent) is {
        Result.ok(value: _) => { }
        Result.error(problem: e) => {
            testing.fail("create_directories failed for " + parent + ": " + e.message)
        }
    }
    when filesystem.write_text(file_path, content) is {
        Result.ok(value: _) => { }
        Result.error(problem: e) => {
            testing.fail("write_text failed for " + file_path + ": " + e.message)
        }
    }
}

function sl_set_stdlib(root: string) {
    when os.set_environment("X_STDLIB", root) is {
        Result.ok(value: _) => { }
        Result.error(problem: e) => {
            testing.fail("set_environment X_STDLIB failed: " + e.message)
        }
    }
}

function sl_restore_env(previous: Option<string>) {
    when previous is {
        Option.some(value: old_value) => {
            os.set_environment("X_STDLIB", old_value)
        }
        Option.none => {
            os.remove_environment("X_STDLIB")
        }
    }
}

function sl_decl_tag(decl: Stage1AstDecl) -> string {
    when decl is {
        Stage1AstDecl.d_module(name: n, pos: _p) => { return "module:" + n }
        Stage1AstDecl.d_import(path: p, alias_name: _a, pos: _p) => { return "import:" + p }
        Stage1AstDecl.d_function(value: fd) => { return "function:" + fd.fname }
        Stage1AstDecl.d_record(value: rd) => { return "record:" + rd.rec_name }
        Stage1AstDecl.d_choice(value: cd) => { return "choice:" + cd.choice_name }
        Stage1AstDecl.d_interface(value: idf) => { return "interface:" + idf.iface_name }
        Stage1AstDecl.d_newtype(name: n, type_params: _tp, ty: _ty, pos: _p) => { return "newtype:" + n }
        Stage1AstDecl.d_alias(name: n, type_params: _tp, ty: _ty, pos: _p) => { return "alias:" + n }
        Stage1AstDecl.d_constant(name: n, ty: _ty, value: _v, pos: _p) => { return "constant:" + n }
        Stage1AstDecl.d_global_asm(template: _t, pos: _p) => { return "global_asm" }
    }
    return "?"
}

function sl_decl_tags_text(program: Stage1AstProgram) -> string {
    let mutable tags: [string] = []
    let mutable i = 0
    while i < program.declarations.length() {
        tags.push(sl_decl_tag(program.declarations[i]))
        i += 1
    }
    return sl_join_strings(tags, ",")
}

function sl_has_decl_tag(program: Stage1AstProgram, tag: string) -> boolean {
    let mutable i = 0
    while i < program.declarations.length() {
        if sl_decl_tag(program.declarations[i]) == tag then {
            return true
        }
        i += 1
    }
    return false
}

function sl_func_module_name(fd: Stage1AstFuncDecl) -> string {
    when fd.fmodule is {
        Option.some(value: m) => { return m }
        Option.none => { return "none" }
    }
    return "none"
}

function sl_find_function(program: Stage1AstProgram, name: string) -> Option<Stage1AstFuncDecl> {
    let mutable i = 0
    while i < program.declarations.length() {
        when program.declarations[i] is {
            Stage1AstDecl.d_function(value: fd) => {
                if fd.fname == name then {
                    return Option.some(value: fd)
                }
            }
            _ => { }
        }
        i += 1
    }
    return Option.none
}

function sl_find_record(program: Stage1AstProgram, name: string) -> Option<Stage1AstRecordDecl> {
    let mutable i = 0
    while i < program.declarations.length() {
        when program.declarations[i] is {
            Stage1AstDecl.d_record(value: rd) => {
                if rd.rec_name == name then {
                    return Option.some(value: rd)
                }
            }
            _ => { }
        }
        i += 1
    }
    return Option.none
}

function sl_expect_func_module(label: string, program: Stage1AstProgram, fname: string, expected: string) {
    when sl_find_function(program, fname) is {
        Option.some(value: fd) => {
            testing.equal(sl_func_module_name(fd), expected, label + ": fmodule of " + fname)
        }
        Option.none => {
            testing.fail(label + ": missing function " + fname)
        }
    }
}

function sl_expect_record_method_module(label: string, program: Stage1AstProgram, rec_name: string, method_name: string, expected: string) {
    when sl_find_record(program, rec_name) is {
        Option.some(value: rd) => {
            let mutable found = false
            let mutable i = 0
            while i < rd.rec_methods.length() {
                if rd.rec_methods[i].fname == method_name then {
                    found = true
                    testing.equal(sl_func_module_name(rd.rec_methods[i]), expected,
                        label + ": fmodule of method " + rec_name + "." + method_name)
                }
                i += 1
            }
            testing.is_true(found, label + ": missing method " + rec_name + "." + method_name)
        }
        Option.none => {
            testing.fail(label + ": missing record " + rec_name)
        }
    }
}

function sl_root_imports_text(program: Stage1AstProgram) -> string {
    let mutable parts: [string] = []
    let mutable i = 0
    while i < program.declarations.length() {
        when program.declarations[i] is {
            Stage1AstDecl.d_import(path: p, alias_name: alias_opt, pos: _pos) => {
                let mutable text = p
                when alias_opt is {
                    Option.some(value: a) => { text = p + " as " + a }
                    Option.none => { }
                }
                parts.push(text)
            }
            _ => { }
        }
        i += 1
    }
    return sl_join_strings(parts, ",")
}

function sl_pairs_text(pairs: [(string, string)]) -> string {
    let mutable parts: [string] = []
    let mutable i = 0
    while i < pairs.length() {
        let (left, right) = pairs[i]
        parts.push(left + "->" + right)
        i += 1
    }
    return sl_join_strings(parts, ",")
}

function sl_module_imports_for(program: Stage1AstProgram, name: string) -> Option<[(string, string)]> {
    let mutable i = 0
    while i < program.module_imports.length() {
        let (mname, imports) = program.module_imports[i]
        if mname == name then {
            return Option.some(value: imports)
        }
        i += 1
    }
    return Option.none
}

function sl_module_symbols_for(program: Stage1AstProgram, name: string) -> Option<[string]> {
    let mutable i = 0
    while i < program.module_symbols.length() {
        let (mname, symbols) = program.module_symbols[i]
        if mname == name then {
            return Option.some(value: symbols)
        }
        i += 1
    }
    return Option.none
}

function sl_module_exports_for(program: Stage1AstProgram, name: string) -> Option<[string]> {
    let mutable i = 0
    while i < program.module_exports.length() {
        let (mname, exports) = program.module_exports[i]
        if mname == name then {
            return Option.some(value: exports)
        }
        i += 1
    }
    return Option.none
}

function sl_module_imports_text(program: Stage1AstProgram) -> string {
    let mutable parts: [string] = []
    let mutable i = 0
    while i < program.module_imports.length() {
        let (mname, imports) = program.module_imports[i]
        parts.push(mname + ":" + sl_pairs_text(imports))
        i += 1
    }
    return sl_join_strings(parts, ";")
}

function sl_module_symbols_text(program: Stage1AstProgram) -> string {
    let mutable parts: [string] = []
    let mutable i = 0
    while i < program.module_symbols.length() {
        let (mname, symbols) = program.module_symbols[i]
        parts.push(mname + ":" + sl_join_strings(symbols, ","))
        i += 1
    }
    return sl_join_strings(parts, ";")
}

function sl_module_exports_text(program: Stage1AstProgram) -> string {
    let mutable parts: [string] = []
    let mutable i = 0
    while i < program.module_exports.length() {
        let (mname, exports) = program.module_exports[i]
        parts.push(mname + ":" + sl_join_strings(exports, ","))
        i += 1
    }
    return sl_join_strings(parts, ";")
}

function sl_constant_modules_text(program: Stage1AstProgram) -> string {
    let mutable parts: [string] = []
    let mutable i = 0
    while i < program.constant_modules.length() {
        let (cname, mname) = program.constant_modules[i]
        parts.push(cname + "=" + mname)
        i += 1
    }
    return sl_join_strings(parts, ",")
}

function sl_expect_symbols_contains(label: string, program: Stage1AstProgram, module_name: string, symbol: string) {
    when sl_module_symbols_for(program, module_name) is {
        Option.some(value: symbols) => {
            testing.is_true(sl_contains_string(symbols, symbol),
                label + ": module_symbols for " + module_name + " should contain " + symbol)
        }
        Option.none => {
            testing.fail(label + ": missing module_symbols for " + module_name)
        }
    }
}

// ---------------------------------------------------------------- fixture tree

function sl_setup_fixture(root: string) {
    sl_write_file(path.join([root, "flatmod.x"]), `module flatmod
export function flat_value() -> integer {
    return 1
}
`)
    sl_write_file(path.join([root, "core", "layered.x"]), `module layered
export function layered_value() -> integer {
    return 2
}
`)
    sl_write_file(path.join([root, "core", "text", "nested_a.x"]), `module nested_a
export function nested_a_value() -> integer {
    return 41
}
`)
    sl_write_file(path.join([root, "core", "text", "sub", "nested_b.x"]), `module nested_b
import nested_a
export function nested_b_value() -> integer {
    return nested_a.value() + 1
}
`)
    sl_write_file(path.join([root, "platform", "sys", "deep", "platmod.x"]), `module platmod
export function platmod_value() -> integer {
    return 7
}
`)
    sl_write_file(path.join([root, "ext", "net", "http", "httpx.x"]), `module httpx
export function httpx_value() -> integer {
    return 9
}
`)
    sl_write_file(path.join([root, "core", "dupmod.x"]), `module dupmod
export function dupmod_value() -> integer {
    return 1
}
`)
    sl_write_file(path.join([root, "ext", "other", "dupmod.x"]), `module dupmod
export function dupmod_value() -> integer {
    return 2
}
`)
    sl_write_file(path.join([root, "core", "cyc_a.x"]), `module cyc_a
import cyc_b
export function cyc_a_value() -> integer {
    return 1
}
`)
    sl_write_file(path.join([root, "core", "cyc_b.x"]), `module cyc_b
import cyc_a
export function cyc_b_value() -> integer {
    return 2
}
`)
    sl_write_file(path.join([root, "core", "selfcyc.x"]), `module selfcyc
import selfcyc
export function selfcyc_value() -> integer {
    return 1
}
`)
    sl_write_file(path.join([root, "core", "alpha.x"]), `module alpha
export function alpha_value() -> integer {
    return 1
}
`)
    sl_write_file(path.join([root, "ext", "alpha.x"]), `module alpha
export function alpha_value() -> integer {
    return 2
}
`)
    sl_write_file(path.join([root, "core", "wrongname.x"]), `module othername
export function wrong_value() -> integer {
    return 1
}
`)
    sl_write_file(path.join([root, "core", "aliasdup.x"]), `module aliasdup
import flatmod as f
import layered as f
export function aliasdup_value() -> integer {
    return 1
}
`)
    sl_write_file(path.join([root, "core", "meta_a.x"]), `module meta_a
export function meta_a_fn() -> integer {
    return 1
}
export record MetaRec {
    value: integer,
    function meta_method(self) -> integer {
        return self.value
    }
}
export choice MetaChoice {
    meta_some(value: integer),
    meta_none,
}
export interface MetaIface {
    function meta_iface_fn(self) -> integer
}
export newtype MetaNew = integer
export alias MetaAlias = integer
export constant META_LIMIT: integer = 5
constant META_HIDDEN = 6
`)
    sl_write_file(path.join([root, "core", "meta_b.x"]), `module meta_b
import meta_a
export function meta_b_fn() -> integer {
    return meta_a.meta_a_fn()
}
`)
    sl_write_file(path.join([root, "core", "noexp.x"]), `module noexp
function noexp_fn() -> integer {
    return 3
}
`)
    sl_write_file(path.join([root, "core", "aliasmod.x"]), `module aliasmod
import flatmod as fm
function aliasmod_fn() -> integer {
    return fm.flat_value()
}
`)
    sl_write_file(path.join([root, "core", "badparse.x"]), `module badparse
function broken() {
    let x =
}
`)
    sl_write_file(path.join([root, "core", "nomod.x"]), `function nomod_fn() -> integer {
    return 4
}
`)
}

// ---------------------------------------------------------------- tests

function test_no_imports() {
    let program = sl_load_ok("no-imports",
        `function main() {
}
`)
    testing.equal(sl_decl_tags_text(program), "function:main",
        "no-imports: declarations unchanged")
    testing.equal(sl_module_imports_text(program), "",
        "no-imports: module_imports unchanged")
    testing.equal(sl_module_symbols_text(program), "",
        "no-imports: module_symbols unchanged")
    testing.equal(sl_module_exports_text(program), "",
        "no-imports: module_exports unchanged")
    testing.equal(sl_constant_modules_text(program), "",
        "no-imports: constant_modules unchanged")
}

function test_simple_and_nested_imports() {
    let program = sl_load_ok("simple/nested",
        `import nested_b
function main() {
}
`)
    testing.equal(sl_decl_tags_text(program),
        "function:nested_a_value,function:nested_b_value,import:nested_b,function:main",
        "simple/nested: declaration order")
    sl_expect_func_module("simple/nested", program, "nested_a_value", "nested_a")
    sl_expect_func_module("simple/nested", program, "nested_b_value", "nested_b")
    sl_expect_func_module("simple/nested", program, "main", "none")
    testing.equal(sl_root_imports_text(program), "nested_b as nested_b",
        "simple/nested: root import rewrite")
    testing.equal(sl_module_imports_text(program), "nested_b:nested_a->nested_a",
        "simple/nested: module_imports")
    testing.equal(sl_module_symbols_text(program),
        "nested_a:nested_a_value;nested_b:nested_b_value",
        "simple/nested: module_symbols")
    testing.equal(sl_module_exports_text(program),
        "nested_a:nested_a_value;nested_b:nested_b_value",
        "simple/nested: module_exports")
    testing.equal(sl_constant_modules_text(program), "",
        "simple/nested: constant_modules")
}

function test_legacy_flat_and_layer() {
    let program = sl_load_ok("legacy",
        `import flatmod
import layered
function main() {
}
`)
    testing.equal(sl_decl_tags_text(program),
        "function:flat_value,function:layered_value,import:flatmod,import:layered,function:main",
        "legacy: declaration order")
    sl_expect_func_module("legacy", program, "flat_value", "flatmod")
    sl_expect_func_module("legacy", program, "layered_value", "layered")
    testing.equal(sl_root_imports_text(program), "flatmod as flatmod,layered as layered",
        "legacy: root import rewrite")
    testing.equal(sl_module_imports_text(program), "", "legacy: module_imports")
    testing.equal(sl_module_symbols_text(program),
        "flatmod:flat_value;layered:layered_value",
        "legacy: module_symbols")
    testing.equal(sl_module_exports_text(program),
        "flatmod:flat_value;layered:layered_value",
        "legacy: module_exports")
}

function test_hierarchical_imports() {
    let p1 = sl_load_ok("hier/layer-qualified",
        `import core.text.nested_a
function main() {
}
`)
    testing.equal(sl_decl_tags_text(p1), "function:nested_a_value,import:nested_a,function:main",
        "hier/layer-qualified: declarations")
    testing.equal(sl_root_imports_text(p1), "nested_a as nested_a",
        "hier/layer-qualified: root import rewrite")
    sl_expect_func_module("hier/layer-qualified", p1, "nested_a_value", "nested_a")

    let p2 = sl_load_ok("hier/relative",
        `import net.http.httpx
function main() {
}
`)
    testing.equal(sl_decl_tags_text(p2), "function:httpx_value,import:httpx,function:main",
        "hier/relative: declarations")
    testing.equal(sl_root_imports_text(p2), "httpx as httpx",
        "hier/relative: root import rewrite")
    sl_expect_func_module("hier/relative", p2, "httpx_value", "httpx")

    let p3 = sl_load_ok("hier/quoted",
        `import "ext/net/http/httpx"
function main() {
}
`)
    testing.equal(sl_decl_tags_text(p3), "function:httpx_value,import:httpx,function:main",
        "hier/quoted: declarations")
    testing.equal(sl_root_imports_text(p3), "httpx as httpx",
        "hier/quoted: root import rewrite")

    let p4 = sl_load_ok("hier/platform-qualified",
        `import platform.sys.deep.platmod
function main() {
}
`)
    testing.equal(sl_decl_tags_text(p4), "function:platmod_value,import:platmod,function:main",
        "hier/platform-qualified: declarations")
    sl_expect_func_module("hier/platform-qualified", p4, "platmod_value", "platmod")

    let p5 = sl_load_ok("hier/relative-suffix",
        `import sys.deep.platmod
function main() {
}
`)
    testing.equal(sl_decl_tags_text(p5), "function:platmod_value,import:platmod,function:main",
        "hier/relative-suffix: declarations")

    let p6 = sl_load_ok("hier/qualified-disambiguates",
        `import core.dupmod
function main() {
}
`)
    testing.equal(sl_decl_tags_text(p6), "function:dupmod_value,import:dupmod,function:main",
        "hier/qualified-disambiguates: declarations")
    sl_expect_func_module("hier/qualified-disambiguates", p6, "dupmod_value", "dupmod")
}

function test_duplicate_basename() {
    let e = sl_expect_error_contains("duplicate",
        `import dupmod
function main() {
}
`, "ambiguous module `dupmod`: duplicate module basename found in ")
    testing.is_true(strings.contains(e.message, "core"), "duplicate: message should mention core path")
    testing.is_true(strings.contains(e.message, "ext"), "duplicate: message should mention ext path")
    testing.equal(e.line, 1, "duplicate: error line")
}

function test_unknown_module() {
    let e1 = sl_expect_error_contains("unknown",
        `import does_not_exist_xyz
function main() {
}
`, "unknown module `does_not_exist_xyz`")
    testing.equal(e1.line, 1, "unknown: error line")
    sl_expect_error_contains("unknown/malformed",
        `import "bad..name"
function main() {
}
`, "unknown module `bad..name`")
    sl_expect_error_contains("unknown/digit",
        `import "9bad"
function main() {
}
`, "unknown module `9bad`")
}

function test_circular_imports() {
    let e1 = sl_expect_error_contains("circular",
        `import cyc_a
function main() {
}
`, "circular import involving module `cyc_a`")
    testing.equal(e1.line, 2, "circular: error line inside cyc_b")
    let e2 = sl_expect_error_contains("self-circular",
        `import selfcyc
function main() {
}
`, "circular import involving module `selfcyc`")
    testing.equal(e2.line, 2, "self-circular: error line inside selfcyc")
}

function test_module_name_collision() {
    let e = sl_expect_error_contains("collision",
        `import core.alpha
import ext.alpha
function main() {
}
`, "module name `alpha` collides between `core.alpha` (")
    testing.is_true(strings.contains(e.message, "and `ext.alpha` ("),
        "collision: message should mention ext.alpha")
    testing.equal(e.line, 2, "collision: error line")
}

function test_declared_name_mismatch() {
    let e = sl_expect_error_contains("declared-mismatch",
        `import wrongname
function main() {
}
`, "module `wrongname` declares itself as `othername`")
    testing.equal(e.line, 1, "declared-mismatch: error line")
}

function test_alias_duplicate() {
    let e = sl_expect_error_contains("alias-duplicate",
        `import aliasdup
function main() {
}
`, "the import name `f` is already used by another import")
    testing.equal(e.line, 3, "alias-duplicate: error line")
}

function test_parse_error_wrapping() {
    let e = sl_expect_error_contains("parse-wrap",
        `import badparse
function main() {
}
`, "in module `badparse` (")
    testing.is_true(strings.contains(e.message, "badparse.x"),
        "parse-wrap: message should include module path")
    testing.is_true(e.line > 0, "parse-wrap: error line should be positive")
}

function test_metadata_and_tagging() {
    let program = sl_load_ok("metadata",
        `import meta_b
function main() {
}
`)
    testing.equal(sl_decl_tags_text(program),
        "function:meta_a_fn,record:MetaRec,choice:MetaChoice,interface:MetaIface,newtype:MetaNew,alias:MetaAlias,constant:META_LIMIT,constant:META_HIDDEN,function:meta_b_fn,import:meta_b,function:main",
        "metadata: declaration order")
    sl_expect_func_module("metadata", program, "meta_a_fn", "meta_a")
    sl_expect_func_module("metadata", program, "meta_b_fn", "meta_b")
    sl_expect_func_module("metadata", program, "main", "none")
    sl_expect_record_method_module("metadata", program, "MetaRec", "meta_method", "meta_a")
    testing.equal(sl_module_symbols_text(program),
        "meta_a:meta_a_fn,MetaRec,MetaChoice,MetaIface,MetaNew,MetaAlias,META_LIMIT,META_HIDDEN;meta_b:meta_b_fn",
        "metadata: module_symbols")
    testing.equal(sl_module_exports_text(program),
        "meta_a:meta_a_fn,MetaRec,MetaChoice,MetaIface,MetaNew,MetaAlias,META_LIMIT;meta_b:meta_b_fn",
        "metadata: module_exports")
    testing.equal(sl_constant_modules_text(program),
        "META_LIMIT=meta_a,META_HIDDEN=meta_a",
        "metadata: constant_modules")
    testing.equal(sl_module_imports_text(program), "meta_b:meta_a->meta_a",
        "metadata: module_imports")
    testing.equal(sl_root_imports_text(program), "meta_b as meta_b",
        "metadata: root import rewrite")
}

function test_no_exports_and_alias() {
    let program = sl_load_ok("no-exports/alias",
        `import noexp
import aliasmod as am
function main() {
}
`)
    testing.equal(sl_decl_tags_text(program),
        "function:noexp_fn,function:flat_value,function:aliasmod_fn,import:noexp,import:aliasmod,function:main",
        "no-exports/alias: declaration order")
    sl_expect_func_module("no-exports/alias", program, "noexp_fn", "noexp")
    sl_expect_func_module("no-exports/alias", program, "flat_value", "flatmod")
    sl_expect_func_module("no-exports/alias", program, "aliasmod_fn", "aliasmod")
    testing.equal(sl_root_imports_text(program), "noexp as noexp,aliasmod as am",
        "no-exports/alias: root import rewrite")
    testing.equal(sl_module_imports_text(program), "aliasmod:fm->flatmod",
        "no-exports/alias: module_imports")
    testing.equal(sl_module_symbols_text(program),
        "noexp:noexp_fn;flatmod:flat_value;aliasmod:aliasmod_fn",
        "no-exports/alias: module_symbols")
    testing.equal(sl_module_exports_text(program), "flatmod:flat_value",
        "no-exports/alias: only modules with exports appear in module_exports")
}

function test_diamond_dependency() {
    let program = sl_load_ok("diamond",
        `import nested_b
import nested_a
function main() {
}
`)
    testing.equal(sl_decl_tags_text(program),
        "function:nested_a_value,function:nested_b_value,import:nested_b,import:nested_a,function:main",
        "diamond: nested_a loaded once")
    testing.equal(sl_module_symbols_text(program),
        "nested_a:nested_a_value;nested_b:nested_b_value",
        "diamond: module_symbols once")
    testing.equal(sl_module_imports_text(program), "nested_b:nested_a->nested_a",
        "diamond: module_imports")
}

function test_module_without_header() {
    let program = sl_load_ok("no-header",
        `import nomod
function main() {
}
`)
    testing.equal(sl_decl_tags_text(program),
        "function:nomod_fn,import:nomod,function:main",
        "no-header: declarations")
    sl_expect_func_module("no-header", program, "nomod_fn", "nomod")
    testing.equal(sl_module_symbols_text(program), "nomod:nomod_fn",
        "no-header: module_symbols")
    testing.equal(sl_module_exports_text(program), "",
        "no-header: module_exports")
}

function test_real_stdlib_module() {
    let mutable cwd = "."
    when os.current_directory() is {
        Result.ok(value: dir) => { cwd = dir }
        Result.error(problem: e) => { testing.fail("current_directory failed: " + e.message) }
    }
    let repo_stdlib = path.join([cwd, "stdlib"])
    testing.is_true(filesystem.is_directory(repo_stdlib),
        "real stdlib: expected " + repo_stdlib + " to exist (run from repository root)")
    sl_set_stdlib(repo_stdlib)
    let program = sl_load_ok("real/errors",
        `import errors
function main() {
}
`)
    testing.is_true(sl_has_decl_tag(program, "choice:ErrorKind"),
        "real/errors: ErrorKind choice loaded")
    testing.is_true(sl_has_decl_tag(program, "record:Error"),
        "real/errors: Error record loaded")
    testing.is_true(sl_has_decl_tag(program, "function:errors_new"),
        "real/errors: errors_new loaded")
    testing.is_true(sl_has_decl_tag(program, "function:main"),
        "real/errors: root main preserved")
    sl_expect_func_module("real/errors", program, "errors_new", "errors")
    sl_expect_func_module("real/errors", program, "errors_is_ok", "errors")
    sl_expect_symbols_contains("real/errors", program, "errors", "ErrorKind")
    sl_expect_symbols_contains("real/errors", program, "errors", "Error")
    sl_expect_symbols_contains("real/errors", program, "errors", "errors_new")
    testing.is_none(sl_module_exports_for(program, "errors"),
        "real/errors: errors has no export declarations")
    testing.is_none(sl_module_imports_for(program, "errors"),
        "real/errors: errors has no imports")
    testing.equal(sl_constant_modules_text(program), "",
        "real/errors: no constant modules")
    testing.equal(sl_root_imports_text(program), "errors as errors",
        "real/errors: root import rewrite")

    let limits_program = sl_load_ok("real/limits",
        `import limits
function main() {
}
`)
    testing.is_true(limits_program.constant_modules.length() > 50,
        "real/limits: constant_modules populated")
    let (first_const, first_mod) = limits_program.constant_modules[0]
    testing.equal(first_const, "LIMITS_INTEGER_MAX", "real/limits: first constant")
    testing.equal(first_mod, "limits", "real/limits: constant module name")
    sl_expect_symbols_contains("real/limits", limits_program, "limits", "LIMITS_INTEGER_MAX")
    testing.is_none(sl_module_exports_for(limits_program, "limits"),
        "real/limits: limits has no export declarations")

    // Blank X_STDLIB is ignored and the derived ancestor `stdlib` roots are
    // searched (the repository root is an ancestor of both the executable
    // and the current directory).
    when os.set_environment("X_STDLIB", "   ") is {
        Result.ok(value: _) => { }
        Result.error(problem: e) => { testing.fail("set blank X_STDLIB failed: " + e.message) }
    }
    let derived_program = sl_load_ok("real/derived",
        `import errors
function main() {
}
`)
    testing.is_true(sl_has_decl_tag(derived_program, "function:errors_new"),
        "real/derived: errors loaded through ancestor stdlib search")
    sl_expect_func_module("real/derived", derived_program, "errors_new", "errors")
    os.remove_environment("X_STDLIB")
}

function main() {
    let previous = os.environment("X_STDLIB")
    let mutable base = ""
    when filesystem.temporary_directory() is {
        Result.ok(value: dir) => { base = dir }
        Result.error(problem: e) => { testing.fail("temporary_directory failed: " + e.message) }
    }
    let root = path.join([base, "stdlib"])
    sl_setup_fixture(root)
    sl_set_stdlib(root)
    test_no_imports()
    test_simple_and_nested_imports()
    test_legacy_flat_and_layer()
    test_hierarchical_imports()
    test_duplicate_basename()
    test_unknown_module()
    test_circular_imports()
    test_module_name_collision()
    test_declared_name_mismatch()
    test_alias_duplicate()
    test_parse_error_wrapping()
    test_metadata_and_tagging()
    test_no_exports_and_alias()
    test_diamond_dependency()
    test_module_without_header()
    test_real_stdlib_module()
    sl_restore_env(previous)
    when filesystem.remove_all(base) is {
        Result.ok(value: _) => { }
        Result.error(problem: e) => {
            testing.fail("cleanup failed for " + base + ": " + e.message)
        }
    }
    print("stage1 stdlib loader selftest: all checks passed")
}
