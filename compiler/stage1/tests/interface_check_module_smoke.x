// X stage1 self-hosting compiler: interface checker module-mode smoke test
//
// Run from the repository root (module layout via X_STDLIB):
//   X_STDLIB=compiler/stage1/src ./compiler/_build/default/bin/x.exe run compiler/stage1/tests/interface_check_module_smoke.x
//
// This test exercises the modular stage1 sources (src/stage1_parser.x and
// src/stage1_interface_check.x) through the compiler's import loader,
// complementing the self-contained bundle tests/interface_check_selftest.x.

module interface_check_module_smoke

import stage1_ast
import stage1_interface_check
import stage1_parser
import strings
import testing

function smoke_parse(label: string, source: string) -> Stage1AstProgram {
    when stage1_parser.parse(source) is {
        Result.ok(value: program) => { return program }
        Result.error(problem: e) => {
            testing.fail(label + ": parse failed at " + string(e.line) + ":" + string(e.column) + ": " + e.message)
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

function main() {
    let valid = smoke_parse("valid", `interface Printable {
    function show(self) -> string,
}

record PrintableImpl {
    name: string,
    function show(self) -> string { return self.name }
}

function main() {}
`)
    when stage1_interface_check.program(valid) is {
        Result.ok(value: _) => { }
        Result.error(problem: e) => {
            testing.fail("valid interface rejected at " + string(e.line) + ":" + string(e.column) + ": " + e.message)
        }
    }

    let invalid = smoke_parse("invalid", `interface Greeter {
    function hello(self) -> string,
    function bye(self) -> string,
}

record GreeterImpl {
    function hello(self) -> string { return "hi" }
}

function main() {}
`)
    when stage1_interface_check.program(invalid) is {
        Result.ok(value: _) => {
            testing.fail("missing method was accepted")
        }
        Result.error(problem: e) => {
            testing.equal(e.line, 6, "missing method error line")
            testing.equal(e.column, 1, "missing method error column")
            testing.is_true(strings.contains(e.message, "missing method `bye`"),
                "missing method error message: " + e.message)
        }
    }
    print("stage1 interface check module smoke: all checks passed")
}
