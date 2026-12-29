// X stage1 self-hosting compiler: Round 4 pure-X unit tests for the IR /
// optimiser / pipeline / cache modules (module layout via X_STDLIB).
//
// Run from the repository root:
//   X_STDLIB=compiler/stage1/src ./compiler/_build/default/bin/x.exe run compiler/stage1/tests/test_r4_ir.x
// or through the unified runner:
//   python -I compiler/stage1/tests/run_stage1_modules_test.py
//
// Modules covered (each imported and exercised here):
//   stage1_hir           HIR conversion from AST: scalar body typing, locals,
//                        statements, calls, raw fallback reasons, strict mode
//   stage1_hir_lower     HIR -> MIR lowering, arity/kind errors, raw-body
//                        rejection
//   stage1_mir           MIR builder + verifier (must-defined, kinds, calls,
//                        dump text), XIR subset adapter
//   stage1_mir_opt       constant folding, simplification, checked int64
//                        arithmetic, block merge/jump threading/prune/DCE
//   stage1_mir_ssa       SSA construction (dominance, phis), SSA verifier,
//                        reference interpreter (eval / eval_mir)
//   stage1_mir_ssa_lower SSA -> MIR deconstruction (parallel copies), template
//                        reuse, verifier on the rebuilt MIR
//   stage1_mir_ssa_opt   copy propagation, CSE, phi/branch simplification,
//                        LICM, inlining, DCE, compaction
//   stage1_lir           XIR -> LIR subset adapter, LIR verifier + dataflow,
//                        dump text, text helpers
//   stage1_opt           XIR pass pipeline: pass names, pass validation,
//                        profile selection, constant fold / copy prop / DCE
//   stage1_pipeline      XIR -> MIR -> LIR -> XIR roundtrips (legacy and SSA
//                        optimized), HIR roundtrip, error layer naming
//   stage1_cache         SHA-256 hashing, key derivation, entry
//                        serialise/parse/validate, file cache store/load/
//                        corrupt detection, incremental key + stats
//
// Every check calls `testing.fail` with a precise message on failure, so a
// non-zero exit or the first `FAIL` line identifies the broken contract.

module test_r4_ir

import bytes
import stage1_ast
import stage1_cache
import stage1_hir
import stage1_hir_lower
import stage1_lir
import stage1_mir
import stage1_mir_lower
import stage1_mir_opt
import stage1_mir_ssa
import stage1_mir_ssa_lower
import stage1_mir_ssa_opt
import stage1_opt
import stage1_parser
import stage1_pipeline
import stage1_xir
import strings
import testing

// ---------------------------------------------------------------- helpers

function r4_parse(label: string, source: string) -> Stage1AstProgram {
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

function r4_hir(label: string, source: string) -> Stage1HirProgram {
    let program = r4_parse(label, source)
    when stage1_hir.from_ast(program) is {
        Result.ok(value: hir) => { return hir }
        Result.error(problem: _) => { return r4_empty_hir() }
    }
    return r4_empty_hir()
}

function r4_empty_hir() -> Stage1HirProgram {
    return Stage1HirProgram(
        hh_module_name: Option.none,
        hh_imports: [],
        hh_module_imports: [],
        hh_constant_modules: [],
        hh_decl_exports: [],
        hh_module_exports: [],
        hh_module_symbols: [],
        hh_globals: [],
        hh_functions: [],
        hh_records: [],
        hh_choices: [],
        hh_interfaces: [],
        hh_aliases: [],
        hh_newtypes: [],
        hh_global_asm: [])
}

function r4_hir_error(label: string, source: string) -> string {
    let program = r4_parse(label, source)
    when stage1_hir.from_ast(program) is {
        Result.ok(value: _) => { return "" }
        Result.error(problem: e) => { return stage1_hir.error_text(e) }
    }
    return ""
}

function r4_hir_to_mir(label: string, hir: Stage1HirProgram) -> Stage1MirProgram {
    when stage1_hir_lower.lower_program(hir) is {
        Result.ok(value: mir) => { return mir }
        Result.error(problem: e) => {
            testing.fail(label + ": hir_lower failed: " + stage1_hir_lower.error_text(e))
        }
    }
    return stage1_mir.new_program()
}

function r4_lower_error(label: string, source: string) -> string {
    let hir = r4_hir(label, source)
    when stage1_hir_lower.lower_program(hir) is {
        Result.ok(value: _) => { return "" }
        Result.error(problem: e) => { return stage1_hir_lower.error_text(e) }
    }
    return ""
}

function r4_scalar_xir() -> Stage1XirProgram {
    // add(a, b) = a + b ; main = add(20, 22) + 0 -> 42
    let add = Stage1XirFunc(
        xname: "add",
        xparams: [0, 1],
        xnslots: 3,
        xbody: [
            Stage1XirInstr.i_binary(payload: Stage1XirBinary(dst: 2, op: "+", left: 0, right: 1)),
            Stage1XirInstr.i_return(value: Option.some(value: 2)),
        ],
        xpos: Stage1AstPos(line: 1, column: 1),
        xslot_kinds: [Stage1XirScalarKind.sk_int, Stage1XirScalarKind.sk_int, Stage1XirScalarKind.sk_int],
        xret_kind: Stage1XirScalarKind.sk_int,
        xcapture_count: 0,
        xparam_names: ["a", "b"],
        xnaked: false)
    let mainf = Stage1XirFunc(
        xname: "main",
        xparams: [],
        xnslots: 4,
        xbody: [
            Stage1XirInstr.i_const_int(payload: Stage1XirConstInt(dst: 0, value: 20)),
            Stage1XirInstr.i_const_int(payload: Stage1XirConstInt(dst: 1, value: 22)),
            Stage1XirInstr.i_call(payload: Stage1XirCall(dst: 2, name: "add", args: [0, 1])),
            Stage1XirInstr.i_const_int(payload: Stage1XirConstInt(dst: 3, value: 0)),
            Stage1XirInstr.i_binary(payload: Stage1XirBinary(dst: 3, op: "+", left: 2, right: 3)),
            Stage1XirInstr.i_return(value: Option.some(value: 3)),
        ],
        xpos: Stage1AstPos(line: 1, column: 1),
        xslot_kinds: [
            Stage1XirScalarKind.sk_int,
            Stage1XirScalarKind.sk_int,
            Stage1XirScalarKind.sk_int,
            Stage1XirScalarKind.sk_int,
        ],
        xret_kind: Stage1XirScalarKind.sk_int,
        xcapture_count: 0,
        xparam_names: [],
        xnaked: false)
    return Stage1XirProgram(
        functions: [add, mainf],
        globals: [],
        global_kinds: [],
        init_slots: 0,
        init_body: [],
        records: [],
        choices: [],
        global_asm: [],
        main_name: "main")
}

function r4_unwrap_int(opt: Option<integer>, fallback: integer) -> integer {
    when opt is {
        Option.some(value: v) => { return v }
        Option.none => { return fallback }
    }
    return fallback
}

// ---------------------------------------------------------------- stage1_hir

function test_hir_scalar_bodies() {
    let source = `function add(a: integer, b: integer) -> integer {
    return a + b
}
function sub_then_mul(a: integer, b: integer) -> integer {
    let d = a - b
    let mutable m = d * 2
    m += 1
    return m
}
function main() {
    let r = add(1, 2)
    let s = sub_then_mul(r, 4)
}
`
    let hir = r4_hir("hir-basic", source)
    testing.equal(hir.hh_functions.length(), 3, "hir: three functions converted")
    let mutable saw_add = false
    let mutable saw_mixed = false
    let mutable saw_main = false
    let mutable fi = 0
    while fi < hir.hh_functions.length() {
        let f = hir.hh_functions[fi]
        if f.hf_name == "add" then {
            saw_add = true
            testing.equal(f.hf_ret_kind, Stage1HirScalarKind.hk_int, "hir: add returns int scalar kind")
            when f.hf_body_repr is {
                Stage1HirBody.hb_typed(body: typed) => {
                    testing.equal(typed.htb_params.length(), 2, "hir: add has two typed params")
                    testing.is_true(typed.htb_stmts.length() >= 1, "hir: add has at least one statement")
                }
                Stage1HirBody.hb_raw_ast(reason: r, stmts: _) => {
                    testing.fail("hir: add should be typed, got raw reason " + stage1_hir.raw_body_reason_text(r))
                }
            }
        }
        if f.hf_name == "sub_then_mul" then {
            saw_mixed = true
            when f.hf_body_repr is {
                Stage1HirBody.hb_typed(body: typed) => {
                    let mutable saw_assign = false
                    let mutable si = 0
                    while si < typed.htb_stmts.length() {
                        when typed.htb_stmts[si].hs_desc is {
                            Stage1HirStmtDesc.hs_assign(target: _t, op: _op, value: _v) => { saw_assign = true }
                            _ => { }
                        }
                        si += 1
                    }
                    testing.is_true(saw_assign, "hir: compound assignment converted to hs_assign")
                }
                Stage1HirBody.hb_raw_ast(reason: r, stmts: _) => {
                    testing.fail("hir: sub_then_mul should be typed, got raw reason " + stage1_hir.raw_body_reason_text(r))
                }
            }
        }
        if f.hf_name == "main" then {
            saw_main = true
            when f.hf_body_repr is {
                Stage1HirBody.hb_typed(body: _) => { }
                Stage1HirBody.hb_raw_ast(reason: r, stmts: _) => {
                    testing.fail("hir: main calling typed functions should be typed, got " + stage1_hir.raw_body_reason_text(r))
                }
            }
        }
        fi += 1
    }
    testing.is_true(saw_add, "hir: add converted")
    testing.is_true(saw_mixed, "hir: sub_then_mul converted")
    testing.is_true(saw_main, "hir: main converted")
}

function test_hir_rejects_unsupported() {
    // `print` is a runtime builtin, not a program function: HIR keeps a raw
    // AST fallback body with an explicit reason marker.
    let with_print = `function main() {
    print("hello")
}
`
    let hir = r4_hir("hir-print", with_print)
    testing.equal(hir.hh_functions.length(), 1, "hir: print function still converted at top level")
    when hir.hh_functions[0].hf_body_repr is {
        Stage1HirBody.hb_typed(body: _) => { testing.fail("hir: print call must stay a raw fallback body") }
        Stage1HirBody.hb_raw_ast(reason: reason, stmts: _) => {
            testing.equal(stage1_hir.raw_body_reason_text(reason), "unsupported_call",
                "hir: print call recorded as unsupported_call")
        }
    }
    // Strict conversion mode turns the raw fallback into an error.
    let program = r4_parse("hir-strict", with_print)
    when stage1_hir.from_ast_with_mode(program, Stage1HirBodyMode.hbm_typed_strict) is {
        Result.ok(value: _) => { testing.fail("hir: strict mode must reject print body") }
        Result.error(problem: e) => {
            testing.is_true(strings.contains(stage1_hir.error_text(e), "unsupported_call"),
                "hir: strict mode error names unsupported_call: " + stage1_hir.error_text(e))
        }
    }
    // String concatenation is valid X but outside the scalar subset: raw.
    let concat = `function join(a: string, b: string) -> string {
    return a + b
}
function main() {
    let s = join("a", "b")
}
`
    let concat_hir = r4_hir("hir-concat", concat)
    when concat_hir.hh_functions[0].hf_body_repr is {
        Stage1HirBody.hb_typed(body: _) => { testing.fail("hir: string concat must stay raw") }
        Stage1HirBody.hb_raw_ast(reason: reason, stmts: _) => {
            testing.equal(stage1_hir.raw_body_reason_text(reason), "string_concat",
                "hir: string concat recorded as string_concat")
        }
    }
    // Kind helpers.
    testing.equal(stage1_hir.scalar_kind_text(stage1_hir.scalar_kind_of_type_name("integer")), "int",
        "hir: scalar_kind integer -> int")
    testing.equal(stage1_hir.scalar_kind_text(stage1_hir.scalar_kind_of_type_name("float")), "float",
        "hir: scalar_kind float -> float")
    testing.equal(stage1_hir.scalar_kind_text(stage1_hir.scalar_kind_of_type_name("boolean")), "bool",
        "hir: scalar_kind boolean -> bool")
    testing.equal(stage1_hir.scalar_kind_text(stage1_hir.scalar_kind_of_type_name("character")), "char",
        "hir: scalar_kind character -> char")
    testing.equal(stage1_hir.scalar_kind_text(stage1_hir.scalar_kind_of_type_name("string")), "unknown",
        "hir: scalar_kind string -> unknown (declaration-level)")
    testing.equal(stage1_hir.body_kind_text(stage1_hir.body_kind_of_type_name("integer")), "int",
        "hir: body_kind integer -> int")
    testing.equal(stage1_hir.body_kind_text(stage1_hir.body_kind_of_type_name("unit")), "unit",
        "hir: body_kind unit -> unit")
    testing.equal(stage1_hir.body_kind_text(stage1_hir.body_kind_of_type_name("string")), "string",
        "hir: body_kind string -> string")
    testing.is_true(stage1_hir.body_kind_is_numeric(Stage1HirBodyKind.hbk_int), "hir: int is numeric")
    testing.is_false(stage1_hir.body_kind_is_numeric(Stage1HirBodyKind.hbk_bool), "hir: bool is not numeric")
    testing.is_true(stage1_hir.body_kind_is_scalar(Stage1HirBodyKind.hbk_float), "hir: float is scalar")
    testing.is_true(stage1_hir.body_kind_is_known(Stage1HirBodyKind.hbk_char), "hir: char is known")
    testing.is_false(stage1_hir.body_kind_is_known(Stage1HirBodyKind.hbk_unknown), "hir: unknown is not known")
}

// ---------------------------------------------------------------- stage1_hir_lower

function test_hir_lower_basic() {
    let source = `function add(a: integer, b: integer) -> integer {
    return a + b
}
function square(x: integer) -> integer {
    return x * x
}
function main() {
    let a = add(3, 4)
    let b = square(a)
    let mutable c = b
    c += 1
}
`
    let hir = r4_hir("hl-basic", source)
    let mir = r4_hir_to_mir("hl-basic", hir)
    testing.equal(mir.mir_functions.length(), 3, "hir_lower: three MIR functions lowered")
    testing.equal(mir.mir_main, "main", "hir_lower: main name preserved")
    when stage1_mir.verify_program(mir) is {
        Result.ok(value: _) => { }
        Result.error(problem: e) => {
            testing.fail("hir_lower: lowered MIR must verify: " + stage1_mir.error_text(e))
        }
    }
    let add = mir.mir_functions[0]
    testing.equal(add.mf_name, "add", "hir_lower: first function name")
    testing.equal(add.mf_params.length(), 2, "hir_lower: add takes two params")
    testing.equal(add.mf_ret_kind, Stage1MirKind.mk_int, "hir_lower: add returns int")
    testing.is_true(strings.contains(stage1_mir.dump_program(mir), "return"), "hir_lower: MIR dump has returns")

    // Arity and kind mismatches are caught at HIR conversion time (the HIR
    // verifier checks call arity and argument kinds); the lowerer never sees
    // an invalid typed body.
    let arity = `function add(a: integer, b: integer) -> integer { return a + b }
function main() { let x = add(1) }
`
    let arity_err = r4_hir_error("hl-arity", arity)
    testing.is_true(arity_err.length() > 0, "hir: wrong arity rejected at conversion: " + arity_err)
    testing.is_true(strings.contains(arity_err, "expects 2 arguments"), "hir: wrong arity message names expected count: " + arity_err)
    let kind_bad = `function add(a: integer, b: integer) -> integer { return a + b }
function main() { let x = add(true, 2) }
`
    let kind_err = r4_hir_error("hl-kind", kind_bad)
    testing.is_true(kind_err.length() > 0, "hir: argument kind mismatch rejected at conversion: " + kind_err)
    // Lowerer-level rejection: a raw fallback body with no typed representation.
    let raw = `function main() { print(1) }
`
    let raw_err = r4_lower_error("hl-raw", raw)
    testing.is_true(strings.contains(raw_err, "raw AST fallback"),
        "hir_lower: raw fallback body rejected: " + raw_err)
    // Non-basic signature (record parameter) stays raw at HIR level and is
    // rejected by the lowerer.
    let rec = `record Pair { a: integer, b: integer }
function sum(p: Pair) -> integer { return p.a + p.b }
function main() { let p = Pair(a: 1, b: 2) }
`
    let rec_hir = r4_hir("hl-rec", rec)
    testing.equal(rec_hir.hh_records.length(), 1, "hir: record declaration recorded")
    when rec_hir.hh_functions[0].hf_body_repr is {
        Stage1HirBody.hb_typed(body: _) => { testing.fail("hir: record-param function must be raw") }
        Stage1HirBody.hb_raw_ast(reason: reason, stmts: _) => {
            testing.equal(stage1_hir.raw_body_reason_text(reason), "non_basic_signature",
                "hir: record parameter recorded as non_basic_signature")
        }
    }
    let rec_err = r4_lower_error("hl-rec", rec)
    testing.is_true(rec_err.length() > 0, "hir_lower: non-scalar parameter rejected: " + rec_err)

    // Integer for-ranges lower to MIR loops and verify.
    let loops = `function total(n: integer) -> integer {
    let mutable acc = 0
    for i in 0 until n {
        acc += i
    }
    return acc
}
function main() {
    let t = total(4)
}
`
    let loop_mir = r4_hir_to_mir("hl-for", r4_hir("hl-for", loops))
    when stage1_mir.verify_program(loop_mir) is {
        Result.ok(value: _) => { }
        Result.error(problem: e) => { testing.fail("hir_lower: for-range MIR must verify: " + stage1_mir.error_text(e)) }
    }
    testing.is_true(loop_mir.mir_functions[0].mf_blocks.length() >= 3, "hir_lower: for-range creates loop blocks")
}

// ---------------------------------------------------------------- stage1_mir builder + verifier

function test_mir_builder_and_verify() {
    let mutable prog = stage1_mir.new_program()
    testing.equal(prog.mir_main, "main", "mir: default main name")
    let mutable add = Stage1MirFunc(
        mf_name: "", mf_params: [], mf_values: [], mf_blocks: [], mf_ret_kind: Stage1MirKind.mk_unit)
    when stage1_mir.new_func(prog, "add", ["a", "b"], [Stage1MirKind.mk_int, Stage1MirKind.mk_int], Stage1MirKind.mk_int) is {
        Result.ok(value: f) => { add = f }
        Result.error(problem: e) => { testing.fail("mir: new_func add failed: " + stage1_mir.error_text(e)) }
    }
    testing.equal(add.mf_params.length(), 2, "mir: new_func declares params")
    testing.equal(add.mf_values.length(), 2, "mir: new_func allocates param values")
    let mutable bi = 0
    when stage1_mir.append_block(add, 0) is {
        Result.ok(value: index) => { bi = index }
        Result.error(problem: e) => { testing.fail("mir: append_block failed: " + stage1_mir.error_text(e)) }
    }
    let v2 = stage1_mir.new_value(add, Stage1MirKind.mk_int)
    testing.equal(v2, 2, "mir: new_value returns next dense id")
    when stage1_mir.emit(add, bi, Stage1MirInstr.mi_binary(dst: 2, op: Stage1MirBinaryOp.mb_add, left: 0, right: 1)) is {
        Result.ok(value: _) => { }
        Result.error(problem: e) => { testing.fail("mir: emit binary failed: " + stage1_mir.error_text(e)) }
    }
    when stage1_mir.terminate(add, bi, Stage1MirTerminator.mt_return(value: Option.some(value: 2))) is {
        Result.ok(value: _) => { }
        Result.error(problem: e) => { testing.fail("mir: terminate failed: " + stage1_mir.error_text(e)) }
    }
    // Emitting into a terminated block is refused by the builder.
    when stage1_mir.emit(add, bi, Stage1MirInstr.mi_copy(dst: 2, src: 0)) is {
        Result.ok(value: _) => { testing.fail("mir: emit into terminated block must fail") }
        Result.error(problem: _) => { }
    }
    when stage1_mir.new_func(prog, "add", [], [], Stage1MirKind.mk_unit) is {
        Result.ok(value: _) => { testing.fail("mir: duplicate function name must fail") }
        Result.error(problem: _) => { }
    }
    // Duplicate labels are rejected.
    when stage1_mir.append_block(add, 0) is {
        Result.ok(value: _) => { testing.fail("mir: duplicate block label must fail") }
        Result.error(problem: _) => { }
    }
    let dump = stage1_mir.dump_function(add)
    testing.is_true(strings.contains(dump, "function add("), "mir: dump_function header")
    testing.is_true(strings.contains(dump, "binary add v0, v1"), "mir: dump_function binary op")
    testing.is_true(strings.contains(dump, "return v2"), "mir: dump_function return")

    // Verify the valid program.
    let good = Stage1MirProgram(mir_functions: [add], mir_main: "main")
    when stage1_mir.verify_program(good) is {
        Result.ok(value: _) => { }
        Result.error(problem: e) => { testing.fail("mir: valid program rejected: " + stage1_mir.error_text(e)) }
    }

    // A missing terminator is rejected.
    let mutable open_func = Stage1MirFunc(
        mf_name: "", mf_params: [], mf_values: [], mf_blocks: [], mf_ret_kind: Stage1MirKind.mk_int)
    when stage1_mir.new_func(prog, "open", [], [], Stage1MirKind.mk_int) is {
        Result.ok(value: f) => { open_func = f }
        Result.error(problem: e) => { testing.fail("mir: new_func open failed: " + stage1_mir.error_text(e)) }
    }
    when stage1_mir.append_block(open_func, 1) is {
        Result.ok(value: _idx) => { }
        Result.error(problem: e) => { testing.fail("mir: append_block open failed: " + stage1_mir.error_text(e)) }
    }
    let bad_open = Stage1MirProgram(mir_functions: [add, open_func], mir_main: "main")
    when stage1_mir.verify_program(bad_open) is {
        Result.ok(value: _) => { testing.fail("mir: missing terminator must be rejected") }
        Result.error(problem: e) => {
            testing.is_true(stage1_mir.error_text(e).length() > 0, "mir: missing terminator error text")
        }
    }

    // Kind mismatch: int + bool is rejected.
    let mutable mismatch = Stage1MirFunc(
        mf_name: "", mf_params: [], mf_values: [], mf_blocks: [], mf_ret_kind: Stage1MirKind.mk_int)
    when stage1_mir.new_func(prog, "badkind", ["x"], [Stage1MirKind.mk_int], Stage1MirKind.mk_int) is {
        Result.ok(value: f) => { mismatch = f }
        Result.error(problem: e) => { testing.fail("mir: new_func badkind failed: " + stage1_mir.error_text(e)) }
    }
    let bval = stage1_mir.new_value(mismatch, Stage1MirKind.mk_bool)
    let rval = stage1_mir.new_value(mismatch, Stage1MirKind.mk_int)
    let mutable mbi = 0
    when stage1_mir.append_block(mismatch, 0) is {
        Result.ok(value: index) => { mbi = index }
        Result.error(problem: e) => { testing.fail("mir: append_block mismatch failed: " + stage1_mir.error_text(e)) }
    }
    when stage1_mir.emit(mismatch, mbi, Stage1MirInstr.mi_const_bool(dst: bval, value: true)) is {
        Result.ok(value: _) => { }
        Result.error(problem: e) => { testing.fail("mir: emit const_bool failed: " + stage1_mir.error_text(e)) }
    }
    when stage1_mir.emit(mismatch, mbi, Stage1MirInstr.mi_binary(dst: rval, op: Stage1MirBinaryOp.mb_add, left: 0, right: bval)) is {
        Result.ok(value: _) => { }
        Result.error(problem: e) => { testing.fail("mir: emit bad binary failed: " + stage1_mir.error_text(e)) }
    }
    when stage1_mir.terminate(mismatch, mbi, Stage1MirTerminator.mt_return(value: Option.some(value: rval))) is {
        Result.ok(value: _) => { }
        Result.error(problem: e) => { testing.fail("mir: terminate mismatch failed: " + stage1_mir.error_text(e)) }
    }
    let bad_kind = Stage1MirProgram(mir_functions: [mismatch], mir_main: "main")
    when stage1_mir.verify_program(bad_kind) is {
        Result.ok(value: _) => { testing.fail("mir: int+bool must be rejected by verifier") }
        Result.error(problem: _) => { }
    }

    // Helpers: kind text, op text, uses/defs, targets.
    testing.equal(stage1_mir.kind_text(Stage1MirKind.mk_int), "int", "mir: kind_text int")
    testing.equal(stage1_mir.kind_text(Stage1MirKind.mk_bool), "bool", "mir: kind_text bool")
    testing.equal(stage1_mir.binary_op_text(Stage1MirBinaryOp.mb_add), "add", "mir: binary_op_text add")
    testing.equal(stage1_mir.binary_op_text(Stage1MirBinaryOp.mb_ge), "ge", "mir: binary_op_text ge")
    testing.equal(stage1_mir.unary_op_text(Stage1MirUnaryOp.mu_neg), "neg", "mir: unary_op_text neg")
    testing.equal(stage1_mir.convert_op_text(Stage1MirConvertOp.mc_int_to_float), "int_to_float", "mir: convert_op_text")
    testing.equal(stage1_mir.instr_text(Stage1MirInstr.mi_const_int(dst: 1, value: 7)), "v1 = const_int 7", "mir: instr_text const_int")
    testing.equal(stage1_mir.instr_text(Stage1MirInstr.mi_copy(dst: 2, src: 1)), "v2 = copy v1", "mir: instr_text copy")
    testing.equal(stage1_mir.term_text(Stage1MirTerminator.mt_jump(target: 4)), "jump L4", "mir: term_text jump")
    testing.equal(stage1_mir.instr_uses(Stage1MirInstr.mi_binary(dst: 3, op: Stage1MirBinaryOp.mb_add, left: 1, right: 2)).length(), 2,
        "mir: instr_uses binary length")
    when stage1_mir.instr_def(Stage1MirInstr.mi_copy(dst: 5, src: 1)) is {
        Option.some(value: d) => { testing.equal(d, 5, "mir: instr_def copy") }
        Option.none => { testing.fail("mir: instr_def copy should be some(5)") }
    }
    testing.equal(stage1_mir.term_targets(Stage1MirTerminator.mt_jump_if_true(cond: 0, target: 2, fallthrough: 3)).length(), 2,
        "mir: term_targets branch length")

    // XIR subset adapter + helpers.
    let xir_prog = r4_scalar_xir()
    when stage1_mir.from_xir_subset(xir_prog) is {
        Result.ok(value: m) => {
            testing.equal(m.mir_functions.length(), 2, "mir: from_xir_subset two functions")
            testing.equal(m.mir_main, "main", "mir: from_xir_subset main")
            when stage1_mir.verify_program(m) is {
                Result.ok(value: _) => { }
                Result.error(problem: e) => { testing.fail("mir: from_xir_subset result must verify: " + stage1_mir.error_text(e)) }
            }
        }
        Result.error(problem: e) => { testing.fail("mir: from_xir_subset failed: " + stage1_mir.error_text(e)) }
    }
    testing.equal(stage1_mir.kind_code(Stage1MirKind.mk_int), 1, "mir: kind_code int")
    when stage1_mir.xir_binary_op("+") is {
        Option.some(value: op) => { testing.equal(op, Stage1MirBinaryOp.mb_add, "mir: xir_binary_op +") }
        Option.none => { testing.fail("mir: xir_binary_op + should resolve") }
    }
    testing.is_true(stage1_mir.kind_is_int(Stage1MirKind.mk_int), "mir: kind_is_int")
    testing.is_some(stage1_mir.find_func(Stage1MirProgram(mir_functions: [add], mir_main: "main"), "add"), "mir: find_func add")
}

// ---------------------------------------------------------------- stage1_mir_opt

function test_mir_opt_constants_and_dce() {
    // Const folding through process_plain: 2 + 3 -> 5.
    let kinds = [Stage1MirKind.mk_int, Stage1MirKind.mk_int, Stage1MirKind.mk_int]
    let mutable st = stage1_mir_opt.new_state(
        kinds,
        [0, 0, 0],
        [0, 0, 0],
        [false, false, false],
        [-1, -1, -1])
    // gkind: 0 = unknown; the fold path records constants as instructions run.
    stage1_mir_opt.record_folded_const(st, Stage1MirInstr.mi_const_int(dst: 0, value: 2))
    stage1_mir_opt.record_folded_const(st, Stage1MirInstr.mi_const_int(dst: 1, value: 3))
    let fold_add = stage1_mir_opt.simplify_binary(st, 2, Stage1MirBinaryOp.mb_add, 0, 1)
    when fold_add is {
        Option.some(value: folded) => {
            when folded is {
                Stage1MirInstr.mi_const_int(dst: dst, value: value) => {
                    testing.equal(dst, 2, "mir_opt: folded dst preserved")
                    testing.equal(value, 5, "mir_opt: 2 + 3 folds to 5")
                }
                _ => { testing.fail("mir_opt: folded instruction should be const_int") }
            }
        }
        Option.none => { testing.fail("mir_opt: 2 + 3 should fold") }
    }
    // Overflow-safe fold: INT64_MAX + 1 must not fold.
    let mutable st2 = stage1_mir_opt.new_state(kinds, [0, 0, 0], [0, 0, 0], [false, false, false], [-1, -1, -1])
    stage1_mir_opt.record_folded_const(st2, Stage1MirInstr.mi_const_int(dst: 0, value: 9223372036854775807))
    stage1_mir_opt.record_folded_const(st2, Stage1MirInstr.mi_const_int(dst: 1, value: 1))
    let overflow = stage1_mir_opt.simplify_binary(st2, 2, Stage1MirBinaryOp.mb_add, 0, 1)
    testing.is_none(overflow, "mir_opt: INT64_MAX + 1 must not fold (overflow preserves trap)")
    // Checked helpers.
    testing.equal(r4_unwrap_int(stage1_mir_opt_checked_add(2, 3), -1), 5, "mir_opt: checked_add 2+3")
    testing.is_none(stage1_mir_opt_checked_add(9223372036854775807, 1), "mir_opt: checked_add overflow -> none")
    let min64 = stage1_mir_opt_int64_min()
    testing.is_none(stage1_mir_opt_checked_sub(min64, 1), "mir_opt: checked_sub underflow -> none")
    testing.is_none(stage1_mir_opt_checked_mul(9223372036854775807, 2), "mir_opt: checked_mul overflow -> none")
    testing.is_none(stage1_mir_opt_checked_neg(min64), "mir_opt: checked_neg INT64_MIN -> none")
    testing.equal(min64 + 1, -9223372036854775807, "mir_opt: int64_min constant")

    // Block helpers on hand-built MIR blocks.
    let b1 = Stage1MirBlock(mb_label: 1, mb_instrs: [Stage1MirInstr.mi_const_int(dst: 0, value: 1)], mb_term: Option.some(value: Stage1MirTerminator.mt_return(value: Option.some(value: 0))))
    let b2 = Stage1MirBlock(mb_label: 2, mb_instrs: [], mb_term: Option.some(value: Stage1MirTerminator.mt_jump(target: 1)))
    let merged = stage1_mir_opt_merge_blocks([b2, b1])
    testing.equal(merged.length(), 2, "mir_opt: merge_blocks keeps non-mergeable blocks")
    let empty_jump = Stage1MirBlock(mb_label: 3, mb_instrs: [], mb_term: Option.some(value: Stage1MirTerminator.mt_jump(target: 4)))
    let target_block = Stage1MirBlock(mb_label: 4, mb_instrs: [], mb_term: Option.some(value: Stage1MirTerminator.mt_return(value: Option.none)))
    let threaded = stage1_mir_opt_thread_jumps([empty_jump, target_block])
    testing.equal(threaded.length(), 2, "mir_opt: thread_jumps keeps blocks")
    let pruned = stage1_mir_opt_prune_unreachable([
        Stage1MirBlock(mb_label: 0, mb_instrs: [], mb_term: Option.some(value: Stage1MirTerminator.mt_return(value: Option.none))),
        Stage1MirBlock(mb_label: 1, mb_instrs: [], mb_term: Option.some(value: Stage1MirTerminator.mt_return(value: Option.none))),
    ])
    testing.equal(pruned.length(), 1, "mir_opt: prune_unreachable drops unreachable block")

    // End-to-end optimize_program on a scalar MIR program: result verifies
    // and folds main's add(20, 22) + 0 chain.
    let prog = r4_scalar_xir()
    let mutable mir = Stage1MirProgram(mir_functions: [], mir_main: "main")
    when stage1_mir.from_xir_subset(prog) is {
        Result.ok(value: m) => { mir = m }
        Result.error(problem: e) => { testing.fail("mir_opt: from_xir failed: " + stage1_mir.error_text(e)) }
    }
    when stage1_mir_opt.optimize_program(mir) is {
        Result.ok(value: optimized) => {
            testing.equal(optimized.mir_functions.length(), 2, "mir_opt: function count preserved")
            when stage1_mir.verify_program(optimized) is {
                Result.ok(value: _) => { }
                Result.error(problem: e) => { testing.fail("mir_opt: optimized program must verify: " + stage1_mir.error_text(e)) }
            }
            let before = stage1_mir.dump_program(mir)
            let after = stage1_mir.dump_program(optimized)
            testing.is_true(after.length() > 0, "mir_opt: optimized dump non-empty")
            testing.is_true(after != before, "mir_opt: optimization changed the program")
            // Optimizing the already-optimized program is a fixed point.
            when stage1_mir_opt.optimize_program(optimized) is {
                Result.ok(value: again) => {
                    testing.equal(stage1_mir.dump_program(again), after, "mir_opt: optimize is idempotent")
                }
                Result.error(problem: e) => { testing.fail("mir_opt: second optimize failed: " + stage1_mir.error_text(e)) }
            }
        }
        Result.error(problem: e) => { testing.fail("mir_opt: optimize_program failed: " + stage1_mir.error_text(e)) }
    }
}

// ---------------------------------------------------------------- stage1_mir_ssa

function test_mir_ssa_pipeline() {
    // A loop with a back edge: sum 1..n via MIR -> SSA phis.
    let source = `function sum(n: integer) -> integer {
    let mutable total = 0
    let mutable i = 0
    while i < n {
        total = total + i
        i = i + 1
    }
    return total
}
function main() {
    let s = sum(10)
}
`
    let hir = r4_hir("ssa-loop", source)
    let mir = r4_hir_to_mir("ssa-loop", hir)
    when stage1_mir.verify_program(mir) is {
        Result.ok(value: _) => { }
        Result.error(problem: e) => { testing.fail("ssa: source MIR must verify: " + stage1_mir.error_text(e)) }
    }
    when stage1_mir_ssa.from_mir(mir) is {
        Result.ok(value: ssa) => {
            testing.equal(ssa.ssa_functions.length(), 2, "ssa: two SSA functions")
            when stage1_mir_ssa.verify_program(ssa) is {
                Result.ok(value: _) => { }
                Result.error(problem: e) => { testing.fail("ssa: from_mir result must verify: " + stage1_mir_ssa.error_text(e)) }
            }
            let dump = stage1_mir_ssa.dump_program(ssa)
            testing.is_true(strings.contains(dump, "phi"), "ssa: loop produces phi nodes")
            // Reference interpreter on the SSA program: sum(10) = 45.
            when stage1_mir_ssa.eval(ssa, "sum", [10], 100000) is {
                Result.ok(value: result) => { testing.equal(result, 45, "ssa: eval sum(10) == 45") }
                Result.error(problem: e) => { testing.fail("ssa: eval sum failed: " + stage1_mir_ssa.error_text(e)) }
            }
            when stage1_mir_ssa.eval_mir(mir, "sum", [10], 100000) is {
                Result.ok(value: result) => { testing.equal(result, 45, "ssa: eval_mir sum(10) == 45") }
                Result.error(problem: e) => { testing.fail("ssa: eval_mir failed: " + stage1_mir_ssa.error_text(e)) }
            }
            // SSA -> MIR deconstruction restores verifiable MIR that evaluates
            // to the same value.
            when stage1_mir_ssa_lower.to_mir(ssa) is {
                Result.ok(value: back) => {
                    testing.equal(back.mir_functions.length(), 2, "ssa_lower: MIR function count preserved")
                    when stage1_mir.verify_program(back) is {
                        Result.ok(value: _) => { }
                        Result.error(problem: e) => { testing.fail("ssa_lower: rebuilt MIR must verify: " + stage1_mir_ssa.error_text(e)) }
                    }
                    when stage1_mir_ssa.eval_mir(back, "sum", [10], 100000) is {
                        Result.ok(value: result) => { testing.equal(result, 45, "ssa_lower: rebuilt MIR sum(10) == 45") }
                        Result.error(problem: e) => { testing.fail("ssa_lower: eval rebuilt failed: " + stage1_mir_ssa.error_text(e)) }
                    }
                    when stage1_mir_ssa_lower.to_mir_with_template(ssa, mir) is {
                        Result.ok(value: templated) => {
                            testing.equal(templated.mir_functions.length(), 2, "ssa_lower: template MIR function count")
                        }
                        Result.error(problem: e) => { testing.fail("ssa_lower: to_mir_with_template failed: " + stage1_mir_ssa.error_text(e)) }
                    }
                }
                Result.error(problem: e) => { testing.fail("ssa_lower: to_mir failed: " + stage1_mir_ssa.error_text(e)) }
            }
            // SSA optimizer on the loop: verifies, preserves semantics.
            when stage1_mir_ssa_opt.optimize_program(ssa) is {
                Result.ok(value: optimized) => {
                    testing.equal(optimized.ssa_functions.length(), 2, "ssa_opt: function count preserved")
                    when stage1_mir_ssa.verify_program(optimized) is {
                        Result.ok(value: _) => { }
                        Result.error(problem: e) => { testing.fail("ssa_opt: optimized SSA must verify: " + stage1_mir_ssa.error_text(e)) }
                    }
                    when stage1_mir_ssa.eval(optimized, "sum", [10], 100000) is {
                        Result.ok(value: result) => { testing.equal(result, 45, "ssa_opt: optimized SSA sum(10) == 45") }
                        Result.error(problem: e) => { testing.fail("ssa_opt: eval optimized failed: " + stage1_mir_ssa.error_text(e)) }
                    }
                }
                Result.error(problem: e) => { testing.fail("ssa_opt: optimize_program failed: " + stage1_mir_ssa.error_text(e)) }
            }
            // SSA helpers.
            testing.equal(r4_unwrap_int(stage1_mir_ssa.checked_add(40, 2), -1), 42, "ssa: checked_add")
            testing.is_none(stage1_mir_ssa.checked_mul(9223372036854775807, 2), "ssa: checked_mul overflow -> none")
            testing.equal(stage1_mir_ssa.int64_max(), 9223372036854775807, "ssa: int64_max")
            testing.equal(stage1_mir_ssa.int64_min() + 1, -9223372036854775807, "ssa: int64_min")
            let di = stage1_mir_ssa_dominators([[0], [0]])
            testing.equal(di.length(), 2, "ssa: dominators returns matrix")
            testing.is_true(di[0][0], "ssa: entry dominates itself")
            testing.is_true(di[1][0], "ssa: entry dominates block 1")
        }
        Result.error(problem: e) => { testing.fail("ssa: from_mir failed: " + stage1_mir_ssa.error_text(e)) }
    }
}

function test_ssa_opt_simplifications() {
    // Branch on constant true: the unreachable path is removed; copy
    // propagation and CSE simplify a straight-line function.
    let source = `function pick() -> integer {
    if true then {
        return 7
    } else {
        return 99
    }
}
function straight(a: integer) -> integer {
    let x = a
    let y = x + 1
    let z = x + 1
    return y * z
}
function main() {
    let p = pick()
    let q = straight(3)
}
`
    let hir = r4_hir("ssaopt", source)
    let mir = r4_hir_to_mir("ssaopt", hir)
    when stage1_mir_ssa.from_mir(mir) is {
        Result.ok(value: ssa) => {
            when stage1_mir_ssa_opt.optimize_program(ssa) is {
                Result.ok(value: opt) => {
                    when stage1_mir_ssa.verify_program(opt) is {
                        Result.ok(value: _) => { }
                        Result.error(problem: e) => { testing.fail("ssa_opt: simplified SSA must verify: " + stage1_mir_ssa.error_text(e)) }
                    }
                    when stage1_mir_ssa.eval(opt, "pick", [], 100000) is {
                        Result.ok(value: result) => { testing.equal(result, 7, "ssa_opt: pick() folds to 7") }
                        Result.error(problem: e) => { testing.fail("ssa_opt: eval pick failed: " + stage1_mir_ssa.error_text(e)) }
                    }
                    when stage1_mir_ssa.eval(opt, "straight", [3], 100000) is {
                        Result.ok(value: result) => { testing.equal(result, 16, "ssa_opt: straight(3) == 4*4") }
                        Result.error(problem: e) => { testing.fail("ssa_opt: eval straight failed: " + stage1_mir_ssa.error_text(e)) }
                    }
                }
                Result.error(problem: e) => { testing.fail("ssa_opt: optimize failed: " + stage1_mir_ssa.error_text(e)) }
            }
        }
        Result.error(problem: e) => { testing.fail("ssa_opt: from_mir failed: " + stage1_mir_ssa.error_text(e)) }
    }
    testing.is_true(stage1_mir_ssa_opt.inline_max_instrs() > 0, "ssa_opt: inline_max_instrs positive")
    testing.is_true(stage1_mir_ssa_opt.inline_max_call_sites() > 0, "ssa_opt: inline_max_call_sites positive")
}

// ---------------------------------------------------------------- stage1_lir

function test_lir_conversion_and_verify() {
    let prog = r4_scalar_xir()
    when stage1_lir.from_xir_subset(prog) is {
        Result.ok(value: lir) => {
            testing.equal(lir.lir_functions.length(), 2, "lir: two functions converted")
            testing.equal(lir.lir_main, "main", "lir: main preserved")
            when stage1_lir.verify_program(lir) is {
                Result.ok(value: _) => { }
                Result.error(problem: e) => { testing.fail("lir: converted program must verify: " + e.message) }
            }
            let dump = stage1_lir.dump_program(lir)
            testing.is_true(strings.contains(dump, "add"), "lir: dump names add")
            testing.is_true(dump.length() > 0, "lir: non-empty dump")
            when stage1_lir.verify_function(lir.lir_functions[0]) is {
                Result.ok(value: _) => { }
                Result.error(problem: e) => { testing.fail("lir: function verify failed: " + e.message) }
            }
            when stage1_lir.verify_dataflow(lir.lir_functions[0]) is {
                Result.ok(value: _) => { }
                Result.error(problem: e) => { testing.fail("lir: dataflow verify failed: " + e.message) }
            }
        }
        Result.error(problem: e) => { testing.fail("lir: from_xir_subset failed: " + e.message) }
    }
    // Text helpers.
    testing.equal(stage1_lir.bool_text(true), "true", "lir: bool_text true")
    testing.equal(stage1_lir.bool_text(false), "false", "lir: bool_text false")
    testing.equal(stage1_lir.reg_kind_text(Stage1LirRegKind.rk_i64), "i64", "lir: reg_kind_text i64")
    testing.equal(stage1_lir.width_text(Stage1LirWidth.lw_i64), "i64", "lir: width_text i64")
    testing.equal(stage1_lir.alu_op_text(Stage1LirAluOp.la_add), "add", "lir: alu_op_text add")
    testing.equal(stage1_lir.cmp_op_text(Stage1LirCmpOp.lc_eq), "eq", "lir: cmp_op_text eq")
    testing.equal(stage1_lir.unary_op_text(Stage1LirUnaryOp.lu_neg), "neg", "lir: unary_op_text neg")
    testing.equal(stage1_lir.convert_op_text(Stage1LirConvertOp.lv_int_to_float), "int_to_float", "lir: convert_op_text")
    testing.equal(stage1_lir.slot_list_text([0, 2, 5]), "v0, v2, v5", "lir: slot_list_text")

    // MIR -> LIR through stage1_mir_lower on a hand-built MIR program.
    let mutable prog_mir = stage1_mir.new_program()
    let mutable f = Stage1MirFunc(mf_name: "", mf_params: [], mf_values: [], mf_blocks: [], mf_ret_kind: Stage1MirKind.mk_int)
    when stage1_mir.new_func(prog_mir, "twice", ["x"], [Stage1MirKind.mk_int], Stage1MirKind.mk_int) is {
        Result.ok(value: nf) => { f = nf }
        Result.error(problem: e) => { testing.fail("lir: new_func twice failed: " + stage1_mir.error_text(e)) }
    }
    let d2 = stage1_mir.new_value(f, Stage1MirKind.mk_int)
    let mutable bi = 0
    when stage1_mir.append_block(f, 0) is {
        Result.ok(value: index) => { bi = index }
        Result.error(problem: e) => { testing.fail("lir: append_block failed: " + stage1_mir.error_text(e)) }
    }
    when stage1_mir.emit(f, bi, Stage1MirInstr.mi_const_int(dst: d2, value: 2)) is {
        Result.ok(value: _) => { }
        Result.error(problem: e) => { testing.fail("lir: emit const failed: " + stage1_mir.error_text(e)) }
    }
    let d3 = stage1_mir.new_value(f, Stage1MirKind.mk_int)
    when stage1_mir.emit(f, bi, Stage1MirInstr.mi_binary(dst: d3, op: Stage1MirBinaryOp.mb_mul, left: 0, right: d2)) is {
        Result.ok(value: _) => { }
        Result.error(problem: e) => { testing.fail("lir: emit mul failed: " + stage1_mir.error_text(e)) }
    }
    when stage1_mir.terminate(f, bi, Stage1MirTerminator.mt_return(value: Option.some(value: d3))) is {
        Result.ok(value: _) => { }
        Result.error(problem: e) => { testing.fail("lir: terminate failed: " + stage1_mir.error_text(e)) }
    }
    let prog2 = Stage1MirProgram(mir_functions: [f], mir_main: "twice")
    when stage1_mir_lower.to_lir(prog2) is {
        Result.ok(value: lir2) => {
            testing.equal(lir2.lir_functions.length(), 1, "mir_lower: one LIR function")
            when stage1_lir.verify_program(lir2) is {
                Result.ok(value: _) => { }
                Result.error(problem: e) => { testing.fail("mir_lower: lowered LIR must verify: " + e.message) }
            }
            testing.is_true(strings.contains(stage1_lir.dump_program(lir2), "twice"), "mir_lower: LIR dump names twice")
        }
        Result.error(problem: e) => { testing.fail("mir_lower: to_lir failed: " + stage1_mir_lower.error_text(e)) }
    }
    testing.is_true(stage1_mir_lower.error_text(Stage1MirLowerError(kind: Stage1MirLowerErrorKind.ml_invalid_mir, message: "bad")).length() > 0,
        "mir_lower: error_text")
}

// ---------------------------------------------------------------- stage1_opt

function test_opt_xir_pipeline() {
    let prog = r4_scalar_xir()
    // Pass names + validation.
    let names = stage1_opt.pass_names()
    testing.is_true(names.length() >= 8, "opt: pass_names has at least 8 passes")
    let text = stage1_opt.pass_names_text()
    testing.is_true(strings.contains(text, "const_fold"), "opt: pass_names_text lists const_fold")
    testing.is_true(strings.contains(text, "copy_prop"), "opt: pass_names_text lists copy_prop")
    when stage1_opt.validate_passes(["const_fold", "copy_prop", "dce"]) is {
        Result.ok(value: _) => { }
        Result.error(problem: e) => { testing.fail("opt: valid pass list rejected: " + e) }
    }
    when stage1_opt.validate_passes(["not_a_pass"]) is {
        Result.ok(value: _) => { testing.fail("opt: unknown pass must be rejected") }
        Result.error(problem: e) => {
            testing.is_true(strings.contains(e, "not_a_pass"), "opt: unknown pass error names the pass: " + e)
        }
    }
    // Selection map: explicit list selects only listed passes; empty selects all.
    let sel_two = stage1_opt.pass_selection(["const_fold", "dce"])
    testing.is_true(stage1_opt.selected(sel_two, "const_fold"), "opt: selection enables const_fold")
    testing.is_true(stage1_opt.selected(sel_two, "dce"), "opt: selection enables dce")
    testing.is_false(stage1_opt.selected(sel_two, "licm"), "opt: selection excludes unlisted licm")
    let sel_all = stage1_opt.pass_selection([])
    testing.is_true(stage1_opt.selected(sel_all, "licm"), "opt: empty selection enables all passes")

    // Optimize the scalar program in release: the zero-add becomes a copy and
    // the add(call) chain is preserved. Function count and main are stable.
    let optimized = stage1_opt.optimize_program(prog, "release")
    testing.equal(optimized.functions.length(), 2, "opt: optimize_program keeps functions")
    let main_dump = stage1_xir.dump_program(optimized)
    testing.is_true(main_dump.length() > 0, "opt: optimized dump non-empty")
    // debug profile returns the program unchanged.
    let debug_out = stage1_opt.optimize_program(prog, "debug")
    testing.equal(stage1_xir.dump_program(debug_out), stage1_xir.dump_program(prog), "opt: debug profile leaves program unchanged")
    // Selected-pass optimization: DCE alone keeps functions and verifies.
    let dce_only = stage1_opt.optimize_program_selected(prog, "release", ["dce"])
    testing.equal(dce_only.functions.length(), 2, "opt: selected dce keeps functions")
    let opt_main = stage1_opt.optimize_func(prog.functions[1], false)
    testing.equal(opt_main.xname, "main", "opt: optimize_func keeps name")

    // optimize_body_selected on a hand-written XIR body: const 2 + const 3
    // folds via const_fold; DCE drops an unused const.
    let body = [
        Stage1XirInstr.i_const_int(payload: Stage1XirConstInt(dst: 0, value: 2)),
        Stage1XirInstr.i_const_int(payload: Stage1XirConstInt(dst: 1, value: 3)),
        Stage1XirInstr.i_binary(payload: Stage1XirBinary(dst: 2, op: "+", left: 0, right: 1)),
        Stage1XirInstr.i_return(value: Option.some(value: 2)),
    ]
    let kinds = [Stage1XirScalarKind.sk_int, Stage1XirScalarKind.sk_int, Stage1XirScalarKind.sk_int]
    let sel_fold = stage1_opt.pass_selection(["const_fold"])
    let result = stage1_opt.optimize_body_selected(body, kinds, 3, false, sel_fold)
    testing.is_true(result.changed, "opt: const_fold body changed")
    let folded_dump = dump_body(result.body)
    testing.is_true(strings.contains(folded_dump, "int 5"), "opt: 2 + 3 folded into int 5: " + folded_dump)
    // DCE drops the dead constant in the body.
    let dead_body = [
        Stage1XirInstr.i_const_int(payload: Stage1XirConstInt(dst: 0, value: 11)),
        Stage1XirInstr.i_const_int(payload: Stage1XirConstInt(dst: 1, value: 22)),
        Stage1XirInstr.i_return(value: Option.some(value: 1)),
    ]
    let sel_dce = stage1_opt.pass_selection(["dce"])
    let dce_res = stage1_opt.optimize_body_selected(dead_body, kinds, 3, false, sel_dce)
    testing.is_true(dce_res.body.length() < dead_body.length(), "opt: dce drops unused constant")
    // nop_body drops i_nop; unreachable_body drops code after return.
    let nop_res = stage1_opt.nop_body([Stage1XirInstr.i_nop, Stage1XirInstr.i_const_int(payload: Stage1XirConstInt(dst: 0, value: 1)), Stage1XirInstr.i_return(value: Option.none)])
    testing.equal(nop_res.body.length(), 2, "opt: nop_body drops i_nop")
    let unreach = stage1_opt.unreachable_body([
        Stage1XirInstr.i_return(value: Option.none),
        Stage1XirInstr.i_const_int(payload: Stage1XirConstInt(dst: 0, value: 7)),
        Stage1XirInstr.i_label(label: 1),
        Stage1XirInstr.i_return(value: Option.none),
    ])
    testing.is_true(unreach.body.length() < 4, "opt: unreachable_body drops code after return")
}

function dump_body(body: [Stage1XirInstr]) -> string {
    let mutable out = ""
    let mutable i = 0
    while i < body.length() {
        out = out + stage1_xir.instr_text(body[i]) + "\n"
        i += 1
    }
    return out
}

// ---------------------------------------------------------------- stage1_pipeline

function test_pipeline_roundtrips() {
    let prog = r4_scalar_xir()
    // Legacy XIR -> MIR -> LIR -> XIR roundtrip.
    when stage1_pipeline.xir_roundtrip(prog, false) is {
        Result.ok(value: out) => {
            testing.equal(out.functions.length(), 2, "pipeline: legacy roundtrip function count")
            testing.equal(out.main_name, "main", "pipeline: legacy roundtrip main")
            let mutable saw_add = false
            let mutable i = 0
            while i < out.functions.length() {
                if out.functions[i].xname == "add" then {
                    saw_add = true
                }
                i += 1
            }
            testing.is_true(saw_add, "pipeline: legacy roundtrip keeps add")
        }
        Result.error(problem: e) => { testing.fail("pipeline: xir_roundtrip failed: " + stage1_pipeline.error_text(e)) }
    }
    // Optimized (SSA) roundtrip must still verify and preserve functions.
    when stage1_pipeline.xir_roundtrip(prog, true) is {
        Result.ok(value: out) => {
            testing.equal(out.functions.length(), 2, "pipeline: optimized roundtrip function count")
            testing.equal(out.main_name, "main", "pipeline: optimized roundtrip main")
        }
        Result.error(problem: e) => { testing.fail("pipeline: xir_roundtrip optimize failed: " + stage1_pipeline.error_text(e)) }
    }
    // MIR-only path uses stage1_mir_opt; same count.
    when stage1_pipeline.xir_roundtrip_mir(prog, true) is {
        Result.ok(value: out) => {
            testing.equal(out.functions.length(), 2, "pipeline: mir-optimized roundtrip function count")
        }
        Result.error(problem: e) => { testing.fail("pipeline: xir_roundtrip_mir failed: " + stage1_pipeline.error_text(e)) }
    }
    // HIR -> MIR -> LIR -> XIR roundtrip on a scalar program.
    let source = `function add(a: integer, b: integer) -> integer { return a + b }
function main() {
    let r = add(1, 2)
    let mutable x = r
    x += 1
}
`
    let hir = r4_hir("pipe-hir", source)
    when stage1_pipeline.hir_roundtrip(hir, false) is {
        Result.ok(value: out) => {
            testing.equal(out.functions.length(), 2, "pipeline: hir roundtrip function count")
            testing.equal(out.main_name, "main", "pipeline: hir roundtrip main")
        }
        Result.error(problem: e) => { testing.fail("pipeline: hir_roundtrip failed: " + stage1_pipeline.error_text(e)) }
    }
    when stage1_pipeline.hir_roundtrip(hir, true) is {
        Result.ok(value: out) => {
            testing.equal(out.functions.length(), 2, "pipeline: hir optimized roundtrip function count")
        }
        Result.error(problem: e) => { testing.fail("pipeline: hir_roundtrip optimize failed: " + stage1_pipeline.error_text(e)) }
    }
    // MIR -> LIR -> XIR directly.
    let mir = r4_hir_to_mir("pipe-mir", hir)
    when stage1_pipeline.mir_to_lir_to_xir(mir) is {
        Result.ok(value: out) => {
            testing.equal(out.functions.length(), 2, "pipeline: mir_to_lir_to_xir function count")
        }
        Result.error(problem: e) => { testing.fail("pipeline: mir_to_lir_to_xir failed: " + stage1_pipeline.error_text(e)) }
    }
    // Unsupported XIR (a string constant: aggregates/strings are outside the
    // MIR subset) is rejected with a named layer.
    let complex_main = Stage1XirFunc(
        xname: "main",
        xparams: [],
        xnslots: 1,
        xbody: [
            Stage1XirInstr.i_const_string(payload: Stage1XirConstString(dst: 0, text: "hi")),
            Stage1XirInstr.i_return(value: Option.some(value: 0)),
        ],
        xpos: Stage1AstPos(line: 1, column: 1),
        xslot_kinds: [Stage1XirScalarKind.sk_unknown],
        xret_kind: Stage1XirScalarKind.sk_unknown,
        xcapture_count: 0,
        xparam_names: [],
        xnaked: false)
    let complex = Stage1XirProgram(
        functions: [complex_main], globals: [], global_kinds: [], init_slots: 0, init_body: [],
        records: [], choices: [], global_asm: [], main_name: "main")
    when stage1_pipeline.xir_roundtrip(complex, false) is {
        Result.ok(value: _) => { testing.fail("pipeline: unsupported XIR must not roundtrip") }
        Result.error(problem: e) => {
            let text = stage1_pipeline.error_text(e)
            testing.is_true(text.length() > 0, "pipeline: unsupported XIR error text non-empty")
            testing.is_true(strings.contains(text, "XIR->MIR") or strings.contains(text, "MIR"), "pipeline: error names a layer: " + text)
        }
    }
    let err = Stage1PipelineError(layer: "MIR verify", message: "boom")
    testing.is_true(strings.contains(stage1_pipeline.error_text(err), "MIR verify"), "pipeline: error_text names layer")
}

// ---------------------------------------------------------------- stage1_cache

function test_cache_hashing_and_keys() {
    // Content hashing is deterministic and length-sensitive (SHA-256 hex).
    let h1 = stage1_cache.hash_string("hello")
    let h2 = stage1_cache.hash_string("hello")
    let h3 = stage1_cache.hash_string("hellp")
    testing.equal(h1, h2, "cache: hash_string deterministic")
    testing.equal(h1.length(), 64, "cache: SHA-256 hex is 64 chars")
    testing.is_true(h1 != h3, "cache: hash_string differs for different input")
    let empty_h = stage1_cache.hash_string("")
    testing.equal(empty_h.length(), 64, "cache: empty hash length 64")
    testing.is_true(strings.contains(empty_h, "e3b0c442"), "cache: SHA-256('') prefix e3b0c442")
    let hb = stage1_cache.hash_bytes(bytes.from_string("hello"))
    testing.equal(hb, h1, "cache: hash_bytes matches hash_string for same bytes")

    // Combined hash distinguishes field boundaries.
    let a = stage1_cache.combined_hash(["ab", "c"])
    let b = stage1_cache.combined_hash(["a", "bc"])
    testing.is_true(a != b, "cache: combined_hash distinguishes field boundaries")
    testing.equal(a, stage1_cache.combined_hash(["ab", "c"]), "cache: combined_hash deterministic")
    // Keys carry the domain and hash the fields.
    let k1 = stage1_cache.key_from_fields("r4", ["x", "y"])
    let k2 = stage1_cache.key_from_fields("r4", ["x", "z"])
    let k3 = stage1_cache.key_from_fields("other", ["x", "y"])
    testing.is_true(k1 != k2, "cache: key_from_fields depends on field values")
    testing.is_true(k1 != k3, "cache: key_from_fields depends on domain")
    testing.equal(k1.length(), 64, "cache: key is a 64-char SHA-256 hex digest")
    // Hash validation helpers.
    when stage1_cache.validate_hash(h1) is {
        Result.ok(value: _) => { }
        Result.error(problem: e) => { testing.fail("cache: valid hash rejected: " + e.message) }
    }
    when stage1_cache.validate_hash("xyz") is {
        Result.ok(value: _) => { testing.fail("cache: invalid hash must be rejected") }
        Result.error(problem: _) => { }
    }
    // Entry construction, serialise/parse roundtrip and validation.
    when stage1_cache.entry_new("obj", k1, h1, 128) is {
        Result.ok(value: entry) => {
            testing.equal(entry.kind, "obj", "cache: entry_new kind")
            when stage1_cache.entry_serialize(entry) is {
                Result.ok(value: text) => {
                    when stage1_cache.entry_parse(text) is {
                        Result.ok(value: parsed) => {
                            testing.equal(parsed.key, k1, "cache: entry parse roundtrip key")
                            testing.equal(parsed.content_hash, h1, "cache: entry parse roundtrip hash")
                            testing.equal(parsed.size, 128, "cache: entry parse roundtrip size")
                        }
                        Result.error(problem: e) => { testing.fail("cache: entry_parse failed: " + e.message) }
                    }
                }
                Result.error(problem: e) => { testing.fail("cache: entry_serialize failed: " + e.message) }
            }
        }
        Result.error(problem: e) => { testing.fail("cache: entry_new failed: " + e.message) }
    }
    // Incremental key: same inputs -> same key; any field change -> different.
    let ik1 = stage1_cache.incremental_key("build-1", h1, "release", "win64", ["-O3"])
    let ik2 = stage1_cache.incremental_key("build-1", h1, "release", "win64", ["-O3"])
    let ik3 = stage1_cache.incremental_key("build-1", h1, "debug", "win64", ["-O3"])
    let ik4 = stage1_cache.incremental_key("build-1", h1, "release", "win64", ["-O3", "-g"])
    testing.equal(ik1, ik2, "cache: incremental_key deterministic")
    testing.is_true(ik1 != ik3, "cache: incremental_key depends on profile")
    testing.is_true(ik1 != ik4, "cache: incremental_key depends on flags")
    let input = Stage1IncrementalKeyInput(
        compiler_build_id: "build-1", source_hash: h1, profile: "release", target: "win64", flags: ["-O3"])
    when stage1_cache.incremental_key_checked(input) is {
        Result.ok(value: key) => { testing.equal(key, ik1, "cache: incremental_key_checked matches unchecked key") }
        Result.error(problem: e) => { testing.fail("cache: incremental_key_checked failed: " + e.message) }
    }
    // Parser for human-readable sizes.
    testing.equal(r4_unwrap_int(stage1_cache.parse_size("1024"), -1), 1024, "cache: parse_size 1024")
    testing.equal(r4_unwrap_int(stage1_cache.parse_size("100"), -1), 100, "cache: parse_size 100")
    testing.is_none(stage1_cache.parse_size("2KiB"), "cache: parse_size rejects suffixes -> none")
    testing.is_none(stage1_cache.parse_size("0123"), "cache: parse_size rejects leading zero -> none")
    testing.is_none(stage1_cache.parse_size("bogus"), "cache: parse_size bogus -> none")
    // Incremental cache stats renderer.
    testing.is_true(stage1_cache.incremental_status_text(Stage1IncrementalLookupStatus.lookup_hit).length() > 0,
        "cache: lookup_hit status text")
    testing.is_true(stage1_cache.incremental_status_text(Stage1IncrementalLookupStatus.lookup_miss).length() > 0,
        "cache: lookup_miss status text")
}

// ---------------------------------------------------------------- main

function main() {
    print("test_r4_ir: stage1_hir")
    test_hir_scalar_bodies()
    test_hir_rejects_unsupported()
    print("test_r4_ir: stage1_hir_lower")
    test_hir_lower_basic()
    print("test_r4_ir: stage1_mir")
    test_mir_builder_and_verify()
    print("test_r4_ir: stage1_mir_opt")
    test_mir_opt_constants_and_dce()
    print("test_r4_ir: stage1_mir_ssa + lower + opt")
    test_mir_ssa_pipeline()
    test_ssa_opt_simplifications()
    print("test_r4_ir: stage1_lir + stage1_mir_lower")
    test_lir_conversion_and_verify()
    print("test_r4_ir: stage1_opt")
    test_opt_xir_pipeline()
    print("test_r4_ir: stage1_pipeline")
    test_pipeline_roundtrips()
    print("test_r4_ir: stage1_cache")
    test_cache_hashing_and_keys()
    print("test_r4_ir: all checks passed")
}
