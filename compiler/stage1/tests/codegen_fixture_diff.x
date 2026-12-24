// X stage1 self-hosting compiler: fixture differential driver
//
// Runs the stage1 frontend/lowering/codegen pipeline on one X source file and
// writes the emitted C23 translation unit to the output path:
//
//   X_STDLIB=compiler/stage1/src ./compiler/_build/default/bin/x.exe build \
//       compiler/stage1/tests/codegen_fixture_diff.x -o driver.exe
//   ./driver.exe <fixture.x> <out.c>
//
// This file is built in module mode (the stdlib loader resolves the imported
// stage1 modules from X_STDLIB).  At run time X_STDLIB should be unset so the
// stage1 stdlib loader resolves fixture `import` declarations (for example
// `import limits`) against the repository's `stdlib/` directory.
//
// tools/codegen_diff.py builds this driver once, runs it on every positive
// lower_codegen fixture, compares the output byte-for-byte with stage0's
// `x build --emit-c`, and compiles/runs the stage1-emitted C for each fixture.

module codegen_fixture_diff

import filesystem
import stage1_ast
import stage1_codegen
import stage1_interface_check
import stage1_lower
import stage1_parser
import stage1_runtime_c
import stage1_stdlib_loader
import stage1_xir

function codegen_fixture_diff_fail(message: string) {
    print("codegen_fixture_diff: " + message + "\n")
    exit_program(1)
}

function main() {
    let in_path = argument_string(1, "")
    let out_path = argument_string(2, "")
    if in_path.length() == 0 or out_path.length() == 0 then {
        codegen_fixture_diff_fail("usage: codegen_fixture_diff <input.x> <output.c>")
    }
    when filesystem.read_text(in_path) is {
        Result.ok(value: source) => {
            when stage1_parser_parse(source) is {
                Result.ok(value: ast) => {
                    let loaded = stage1_stdlib_loader_load_imports(ast)
                    when stage1_interface_check_program(loaded) is {
                        Result.ok(value: _) => {
                            when stage1_lower_lower_program_result(loaded) is {
                                Result.ok(value: xir) => {
                                    let c = stage1_codegen_emit_program(xir)
                                    when filesystem.write_text(out_path, c) is {
                                        Result.ok(value: _) => { print("ok\n") }
                                        Result.error(problem: e) => { codegen_fixture_diff_fail("write `" + out_path + "`: " + e.message) }
                                    }
                                }
                                Result.error(problem: e) => { codegen_fixture_diff_fail("lower error: " + e.message) }
                            }
                        }
                        Result.error(problem: e) => { codegen_fixture_diff_fail("interface error: " + e.message) }
                    }
                }
                Result.error(problem: e) => { codegen_fixture_diff_fail("parse error: " + e.message) }
            }
        }
        Result.error(problem: e) => { codegen_fixture_diff_fail("read `" + in_path + "`: " + e.message) }
    }
}
