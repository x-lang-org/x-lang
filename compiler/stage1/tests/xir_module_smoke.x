// X stage1 self-hosting compiler: XIR module-mode smoke test
//
// Run from the repository root (module layout via X_STDLIB):
//   X_STDLIB=compiler/stage1/src ./compiler/_build/default/bin/x.exe run compiler/stage1/tests/xir_module_smoke.x
//
// This test exercises the modular stage1 sources (src/stage1_xir.x and its
// dependencies) through the compiler's import loader, complementing the
// self-contained bundle tests/xir_selftest.x.

module xir_module_smoke

import errors
import stage1_ast
import stage1_xir
import testing

function main() {
    testing.equal(stage1_xir.typetest_text(Stage1XirTypetest.tt_record(id: 2)), "record#2",
        "typetest text")
    testing.equal(stage1_xir.string_literal_text("a\"b\n"), `"a\"b\n"`,
        "string literal escaping")

    let main_func = Stage1XirFunc(
        xname: "main",
        xparams: [],
        xnslots: 1,
        xbody: [
            Stage1XirInstr.i_const_int(payload: Stage1XirConstInt(dst: 0, value: 1)),
            Stage1XirInstr.i_return(value: Option.some(value: 0)),
        ],
        xpos: Stage1AstPos(line: 1, column: 1),
        xslot_kinds: [Stage1XirScalarKind.sk_int],
        xret_kind: Stage1XirScalarKind.sk_unknown,
        xcapture_count: 0,
        xparam_names: [],
        xnaked: false)
    let program = Stage1XirProgram(
        functions: [main_func],
        globals: [],
        global_kinds: [],
        init_slots: 1,
        init_body: [
            Stage1XirInstr.i_const_int(payload: Stage1XirConstInt(dst: 0, value: 7)),
        ],
        records: [
            Stage1XirRecordMeta(rm_name: "Point", rm_id: 0, rm_fields: ["x", "y"]),
        ],
        choices: [
            Stage1XirChoiceMeta(cm_name: "Shape", cm_id: 1, cm_variants: [
                Stage1XirVariantMeta(vm_name: "circle", vm_id: 0, vm_fields: ["r"]),
            ]),
        ],
        global_asm: [],
        main_name: "main")
    let expected = `record Point #0
choice Shape #1
  variant circle #0
constant initialization:
  t0 = int 7
function main(slots=1, params=[]):
  t0 = int 1
  return t0
`
    testing.equal(stage1_xir.dump_program(program), expected, "small program dump")
    print("stage1 xir module smoke: all checks passed")
}
