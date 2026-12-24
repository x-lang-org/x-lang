// X stage1 self-hosting compiler: lowering module-mode smoke test
//
// Run from the repository root (module layout via X_STDLIB):
//   X_STDLIB=compiler/stage1/src ./compiler/_build/default/bin/x.exe run compiler/stage1/tests/lower_module_smoke.x
//
// This test exercises the modular stage1 lowering sources (src/stage1_lower.x
// and its dependencies) through the compiler's import loader, complementing
// the self-contained bundle tests/lower_selftest.x.  The expected dump matches
// `x xir` from the OCaml compiler for the same source.

module lower_module_smoke

import stage1_ast
import stage1_lower
import stage1_parser
import stage1_xir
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
    let source = `function add(a: integer, b: integer) -> integer { return a + b }
function main() {
    let mutable x = add(1, 2)
    x += 1
    print(string(x))
}
`
    let program = smoke_parse("smoke", source)
    when stage1_lower.lower_program_result(program) is {
        Result.ok(value: xir) => {
            let expected = `constant initialization:
function add(slots=4, params=[t0, t1]):
  t2 = t0 + t1
  t3 = t2
  return t3
  return
function main(slots=9, params=[]):
  t0 = int 1
  t1 = int 2
  t2 = call add(t0, t1)
  if throw jump L0
  t3 = t2
  t4 = t3
  t5 = int 1
  t6 = t4 + t5
  t3 = t6
  t7 = string(t3)
  t8 = builtin print(t7)
  return
L0:
  rethrow
`
            testing.equal(stage1_xir.dump_program(xir), expected, "smoke: lowered dump")
            testing.equal(xir.functions.length(), 2, "smoke: function count")
            testing.equal(xir.main_name, "main", "smoke: main name")
            testing.equal(xir.functions[1].xslot_kinds.length(), 9,
                "smoke: main slot kinds")
        }
        Result.error(problem: e) => {
            testing.fail("smoke: expected lowering to succeed but got "
                + string(e.line) + ":" + string(e.column) + ": " + e.message)
        }
    }

    let bad = smoke_parse("smoke-bad", `function main() {
    let x = 1
    x = 2
}
`)
    when stage1_lower.lower_program_result(bad) is {
        Result.ok(value: _) => {
            testing.fail("smoke: expected lowering to reject immutable assignment")
        }
        Result.error(problem: e) => {
            testing.equal(e.line, 3, "smoke: error line")
            testing.equal(e.column, 5, "smoke: error column")
            testing.equal(e.message,
                "cannot assign to `x` because it is not declared with `let mutable`",
                "smoke: error message")
        }
    }
    print("stage1 lower module smoke: all checks passed")
}
