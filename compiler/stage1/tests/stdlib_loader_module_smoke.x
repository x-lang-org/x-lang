// X stage1 self-hosting compiler: stdlib loader module-mode smoke test
//
// Run from the repository root (module layout via X_STDLIB):
//   X_STDLIB=compiler/stage1/src ./compiler/_build/default/bin/x.exe run compiler/stage1/tests/stdlib_loader_module_smoke.x
//
// This test exercises the modular stage1 sources (stage1_stdlib_loader,
// stage1_parser, stage1_ast, ...) through the compiler's import loader,
// complementing the self-contained bundle tests/stdlib_loader_selftest.x.

module stdlib_loader_module_smoke

import errors
import filesystem
import os
import path
import stage1_ast
import stage1_parser
import stage1_stdlib_loader
import strings
import testing

function smoke_write_file(file_path: string, content: string) {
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

function smoke_parse(source: string) -> Stage1AstProgram {
    when stage1_parser.parse(source) is {
        Result.ok(value: program) => { return program }
        Result.error(problem: e) => {
            testing.fail("parse failed: " + e.message)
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

function smoke_func_module(program: Stage1AstProgram, name: string) -> string {
    let mutable i = 0
    while i < program.declarations.length() {
        when program.declarations[i] is {
            Stage1AstDecl.d_function(value: fd) => {
                if fd.fname == name then {
                    when fd.fmodule is {
                        Option.some(value: m) => { return m }
                        Option.none => { return "none" }
                    }
                }
            }
            _ => { }
        }
        i += 1
    }
    return "missing"
}

function main() {
    let previous = os.environment("X_STDLIB")
    let mutable base = ""
    when filesystem.temporary_directory() is {
        Result.ok(value: dir) => { base = dir }
        Result.error(problem: e) => { testing.fail("temporary_directory failed: " + e.message) }
    }
    let root = path.join([base, "stdlib"])
    smoke_write_file(path.join([root, "core", "smoke_mod.x"]), `module smoke_mod
export function smoke_value() -> integer {
    return 7
}
`)
    when os.set_environment("X_STDLIB", root) is {
        Result.ok(value: _) => { }
        Result.error(problem: e) => { testing.fail("set_environment failed: " + e.message) }
    }
    let program = smoke_parse(`import smoke_mod
function main() {
}
`)
    let loaded = stage1_stdlib_loader.load_imports(program)
    testing.equal(loaded.declarations.length(), 3, "smoke: loaded declarations")
    testing.equal(smoke_func_module(loaded, "smoke_value"), "smoke_mod",
        "smoke: loaded function tagged with module name")
    testing.equal(smoke_func_module(loaded, "main"), "none",
        "smoke: root function untagged")
    testing.equal(loaded.module_symbols.length(), 1, "smoke: module_symbols entry")
    testing.equal(loaded.module_exports.length(), 1, "smoke: module_exports entry")

    let missing_program = smoke_parse(`import missing_smoke_module_xyz
function main() {
}
`)
    when stage1_stdlib_loader.load_imports_result(missing_program) is {
        Result.ok(value: _) => { testing.fail("smoke: expected missing module error") }
        Result.error(problem: e) => {
            testing.is_true(strings.contains(e.message, "unknown module `missing_smoke_module_xyz`"),
                "smoke: unknown module diagnostic: " + e.message)
        }
    }
    when previous is {
        Option.some(value: old_value) => { os.set_environment("X_STDLIB", old_value) }
        Option.none => { os.remove_environment("X_STDLIB") }
    }
    when filesystem.remove_all(base) is {
        Result.ok(value: _) => { }
        Result.error(problem: e) => { testing.fail("cleanup failed: " + e.message) }
    }
    print("stage1 stdlib loader module smoke: all checks passed")
}
