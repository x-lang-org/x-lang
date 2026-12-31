// X stage1 self-hosting compiler: layered IR pipeline facade (module stage1_pipeline)
//
// Connects the frozen middle-end layers for the scalar subset:
//   XIR -> MIR (stage1_mir) -> [optimize] -> LIR (stage1_mir_lower) ->
//   XIR (stage1_lir)
// and the HIR frontend variant:
//   HIR (stage1_hir) -> MIR (stage1_hir_lower) -> [optimize] -> LIR ->
//   XIR (stage1_lir)
// Both paths share the same post-MIR chain (`stage1_pipeline_mir_to_xir`),
// so a scalar HIR program lowers through the exact MIR -> LIR -> XIR layers
// and release optimization selection as the XIR roundtrip.
//
// Public helpers:
//   stage1_pipeline_lower_hir_program(program) -> Result<Stage1MirProgram, ...>
//       HIR -> verified MIR via stage1_hir_lower (layer "HIR->MIR").
//   stage1_pipeline_mir_to_xir(program, optimize = false)
//       -> Result<Stage1XirProgram, ...>
//       Verify MIR, optionally optimize, MIR->LIR, verify LIR, LIR->XIR.
//   stage1_pipeline_hir_roundtrip(program, optimize = false)
//       -> Result<Stage1XirProgram, ...>
//       HIR -> MIR -> (shared post-MIR chain).
//   stage1_pipeline_xir_roundtrip(program, optimize = false)
//       -> Result<Stage1XirProgram, ...>
//       XIR -> MIR -> (shared post-MIR chain).
//   stage1_pipeline_xir_roundtrip_mir(program, optimize = false)
//       -> Result<Stage1XirProgram, ...>
//       XIR -> MIR -> [stage1_mir_opt legacy optimizer] -> LIR -> XIR
//       (never uses the SSA layer).
//   stage1_pipeline_mir_ssa_eligible / optimize_ssa / optimize_legacy are the
//   existing per-step helpers.
//
// Optimization modes:
//   - optimize == false (debug): no optimization; the flow is unchanged
//     (XIR or HIR) -> MIR -> verify -> LIR -> verify -> XIR.
//   - optimize == true (release): for scalar programs eligible for the SSA
//     layer (all MIR value kinds are int/bool/char/float, return kind is a
//     scalar value or unit, and block labels leave room for the synthetic
//     preheader label), run:
//       MIR -> stage1_mir_ssa.from_mir -> verify (inside from_mir) ->
//       stage1_mir_ssa_opt.optimize_program ->
//       stage1_mir_ssa_lower.to_mir_with_template(opt_ssa, original_mir) ->
//       stage1_mir.verify_program -> LIR
//     The original verified MIR is passed as the template so the optimized
//     MIR keeps its slot table/kinds (and unused slots) for compatibility.
//     Float bits and int<->float conversions are supported structurally by
//     SSA construction, optimization (no float/convert folding) and lowering.
//     If a program is outside the SSA subset, or any SSA-layer call returns a
//     typed Stage1MirSsaError, the pipeline falls back to the legacy
//     `stage1_mir_opt.optimize_program` on the original MIR; the SSA
//     prototype therefore never introduces new release failures and release
//     behavior stays semantically equivalent to the legacy optimizer.
//
// The facade returns typed, prefixed error text so driver and test callers do
// not need to depend on every layer's error type.  Programs outside the scalar
// MIR/LIR subset fail with the layer and instruction/operator named in the
// message instead of being silently passed through.  Existing layer prefixes
// ("XIR->MIR", "MIR verify", "MIR optimize", "MIR->LIR", "LIR verify",
// "LIR->XIR") are preserved; HIR lowering adds the "HIR->MIR" prefix; SSA-layer
// prefixes ("MIR->SSA", "SSA optimize", "SSA->MIR") are used by the exposed
// SSA helper and never replace a legacy error when the fallback runs.

module stage1_pipeline

import bytes
import maps
import sha256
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
import stage1_parallel
import stage1_xir

record Stage1PipelineError {
    layer: string,
    message: string,
}

function stage1_pipeline_error_text(err: Stage1PipelineError) -> string {
    return err.layer + ": " + err.message
}

// True when every function is inside the scalar subset accepted by
// stage1_mir_ssa.from_mir (value kinds int/bool/char/float, return kind value
// or unit) and block labels leave room for the synthetic preheader label.
function stage1_pipeline_mir_ssa_eligible(program: Stage1MirProgram) -> boolean {
    let mutable fi = 0
    while fi < program.mir_functions.length() {
        let func = program.mir_functions[fi]
        if not stage1_mir.kind_is_return(func.mf_ret_kind) then {
            return false
        }
        let mutable vi = 0
        while vi < func.mf_values.length() {
            if not stage1_mir.kind_is_value(func.mf_values[vi].mv_kind) then {
                return false
            }
            vi += 1
        }
        let mutable bi = 0
        while bi < func.mf_blocks.length() {
            if func.mf_blocks[bi].mb_label == 9223372036854775807 then {
                return false
            }
            bi += 1
        }
        fi += 1
    }
    return true
}

// Direct SSA release optimization chain for a verified MIR program:
//   from_mir -> optimize_program -> to_mir_with_template -> MIR verify.
// Errors are typed and prefixed with the failing SSA/MIR layer.  The pipeline
// falls back to stage1_mir_opt when this helper returns an error.
function stage1_pipeline_optimize_ssa(mir: Stage1MirProgram) -> Result<Stage1MirProgram, Stage1PipelineError> {
    let mutable ssa = Stage1MirSsaProgram(ssa_functions: [], ssa_main: "")
    when stage1_mir_ssa.from_mir(mir) is {
        Result.ok(value: built) => { ssa = built }
        Result.error(problem: e) => {
            return Result.error(problem: Stage1PipelineError(
                layer: "MIR->SSA",
                message: stage1_mir_ssa.error_text(e)))
        }
    }
    let mutable opt_ssa = ssa
    when stage1_mir_ssa_opt.optimize_program(ssa) is {
        Result.ok(value: optimized) => { opt_ssa = optimized }
        Result.error(problem: e) => {
            return Result.error(problem: Stage1PipelineError(
                layer: "SSA optimize",
                message: stage1_mir_ssa.error_text(e)))
        }
    }
    let mutable lowered = mir
    when stage1_mir_ssa_lower.to_mir_with_template(opt_ssa, mir) is {
        Result.ok(value: out) => { lowered = out }
        Result.error(problem: e) => {
            return Result.error(problem: Stage1PipelineError(
                layer: "SSA->MIR",
                message: stage1_mir_ssa.error_text(e)))
        }
    }
    when stage1_mir.verify_program(lowered) is {
        Result.error(problem: e) => {
            return Result.error(problem: Stage1PipelineError(
                layer: "MIR verify",
                message: stage1_mir.error_text(e)))
        }
        Result.ok(value: _) => { }
    }
    return Result.ok(value: lowered)
}

function stage1_pipeline_optimize_legacy(mir: Stage1MirProgram) -> Result<Stage1MirProgram, Stage1PipelineError> {
    when stage1_mir_opt.optimize_program(mir) is {
        Result.ok(value: optimized) => {
            return Result.ok(value: optimized)
        }
        Result.error(problem: e) => {
            return Result.error(problem: Stage1PipelineError(
                layer: "MIR optimize",
                message: stage1_mir.error_text(e)))
        }
    }
    return Result.error(problem: Stage1PipelineError(
        layer: "MIR optimize",
        message: "unreachable"))
}

// HIR -> MIR via stage1_hir_lower.  The lowering pass verifies the input HIR
// and the produced MIR itself; errors are surfaced with the "HIR->MIR" layer.
function stage1_pipeline_lower_hir_program(program: Stage1HirProgram) -> Result<Stage1MirProgram, Stage1PipelineError> {
    when stage1_hir_lower_lower_program(program) is {
        Result.ok(value: mir) => {
            return Result.ok(value: mir)
        }
        Result.error(problem: e) => {
            return Result.error(problem: Stage1PipelineError(
                layer: "HIR->MIR",
                message: stage1_hir_lower.error_text(e)))
        }
    }
    return Result.error(problem: Stage1PipelineError(
        layer: "HIR->MIR",
        message: "unreachable"))
}

// Shared MIR -> LIR -> verify -> XIR tail for a verified (and optionally
// optimized) MIR program.
function stage1_pipeline_mir_to_lir_to_xir(mir: Stage1MirProgram) -> Result<Stage1XirProgram, Stage1PipelineError> {
    let mutable lir = Stage1LirProgram(lir_functions: [], lir_main: "")
    when stage1_mir_lower.to_lir(mir) is {
        Result.ok(value: lowered) => { lir = lowered }
        Result.error(problem: e) => {
            return Result.error(problem: Stage1PipelineError(
                layer: "MIR->LIR",
                message: stage1_mir_lower.error_text(e)))
        }
    }
    when stage1_lir.verify_program(lir) is {
        Result.error(problem: e) => {
            return Result.error(problem: Stage1PipelineError(
                layer: "LIR verify",
                message: e.message))
        }
        Result.ok(value: _) => { }
    }
    when stage1_lir.to_xir_subset(lir) is {
        Result.ok(value: lowered) => {
            return Result.ok(value: lowered)
        }
        Result.error(problem: e) => {
            return Result.error(problem: Stage1PipelineError(
                layer: "LIR->XIR",
                message: e.message))
        }
    }
    return Result.error(problem: Stage1PipelineError(
        layer: "pipeline",
        message: "unreachable"))
}

// Shared post-MIR chain for a verified MIR program:
//   [optional optimize] -> MIR->LIR -> LIR verify -> LIR->XIR.
function stage1_pipeline_verified_mir_to_xir(mir: Stage1MirProgram, optimize: boolean) -> Result<Stage1XirProgram, Stage1PipelineError> {
    let mutable optimized = mir
    if optimize then {
        let mutable used_ssa = false
        if stage1_pipeline_mir_ssa_eligible(mir) then {
            when stage1_pipeline_optimize_ssa(mir) is {
                Result.ok(value: ssa_optimized) => {
                    optimized = ssa_optimized
                    used_ssa = true
                }
                Result.error(problem: _ssa_error) => {
                    used_ssa = false
                }
            }
        }
        if not used_ssa then {
            when stage1_pipeline_optimize_legacy(mir) is {
                Result.ok(value: legacy_optimized) => { optimized = legacy_optimized }
                Result.error(problem: e) => {
                    return Result.error(problem: e)
                }
            }
        }
    }
    return stage1_pipeline_mir_to_lir_to_xir(optimized)
}

// Verify a MIR program and run the shared MIR -> [optimize] -> LIR -> XIR
// chain.  This is the post-lowering path shared by XIR and HIR roundtrips.
function stage1_pipeline_mir_to_xir(mir: Stage1MirProgram, optimize: boolean = false) -> Result<Stage1XirProgram, Stage1PipelineError> {
    when stage1_mir.verify_program(mir) is {
        Result.error(problem: e) => {
            return Result.error(problem: Stage1PipelineError(
                layer: "MIR verify",
                message: stage1_mir.error_text(e)))
        }
        Result.ok(value: _) => { }
    }
    return stage1_pipeline_verified_mir_to_xir(mir, optimize)
}

// HIR -> MIR (stage1_hir_lower) -> verify -> [optimize] -> LIR -> verify -> XIR.
function stage1_pipeline_hir_roundtrip(program: Stage1HirProgram, optimize: boolean = false) -> Result<Stage1XirProgram, Stage1PipelineError> {
    let mutable mir = stage1_mir.new_program()
    when stage1_pipeline_lower_hir_program(program) is {
        Result.ok(value: lowered) => { mir = lowered }
        Result.error(problem: e) => {
            return Result.error(problem: e)
        }
    }
    return stage1_pipeline_mir_to_xir(mir, optimize)
}

function stage1_pipeline_xir_roundtrip(program: Stage1XirProgram, optimize: boolean = false) -> Result<Stage1XirProgram, Stage1PipelineError> {
    let mutable mir = stage1_mir.new_program()
    when stage1_mir.from_xir_subset(program) is {
        Result.ok(value: lowered) => { mir = lowered }
        Result.error(problem: e) => {
            return Result.error(problem: Stage1PipelineError(
                layer: "XIR->MIR",
                message: stage1_mir.error_text(e)))
        }
    }
    when stage1_mir.verify_program(mir) is {
        Result.error(problem: e) => {
            return Result.error(problem: Stage1PipelineError(
                layer: "MIR verify",
                message: stage1_mir.error_text(e)))
        }
        Result.ok(value: _) => { }
    }
    return stage1_pipeline_verified_mir_to_xir(mir, optimize)
}

// XIR -> MIR -> [stage1_mir_opt legacy optimizer] -> LIR -> verify -> XIR.
// Unlike `xir_roundtrip`, this never uses the SSA layer; release optimization
// is the legacy MIR optimizer (`stage1_mir_opt`).
function stage1_pipeline_xir_roundtrip_mir(program: Stage1XirProgram, optimize: boolean = false) -> Result<Stage1XirProgram, Stage1PipelineError> {
    let mutable mir = stage1_mir.new_program()
    when stage1_mir.from_xir_subset(program) is {
        Result.ok(value: lowered) => { mir = lowered }
        Result.error(problem: e) => {
            return Result.error(problem: Stage1PipelineError(
                layer: "XIR->MIR",
                message: stage1_mir.error_text(e)))
        }
    }
    when stage1_mir.verify_program(mir) is {
        Result.error(problem: e) => {
            return Result.error(problem: Stage1PipelineError(
                layer: "MIR verify",
                message: stage1_mir.error_text(e)))
        }
        Result.ok(value: _) => { }
    }
    let mutable optimized = mir
    if optimize then {
        when stage1_pipeline_optimize_legacy(mir) is {
            Result.ok(value: out) => { optimized = out }
            Result.error(problem: e) => { return Result.error(problem: e) }
        }
    }
    return stage1_pipeline_mir_to_lir_to_xir(optimized)
}

// ---------------------------------------------------------------- parallel function optimization
//
// Parallelized equivalent of `stage1_opt.optimize_program_selected`: the same
// inline fixpoint runs first (program-level), then the independent per-function
// optimization is mapped over the functions.  With one worker (or a single
// function) this delegates to the exact sequential Stage 1 optimizer path; with
// `workers > 1` the functions are optimized on real OS worker threads through
// `stage1_parallel.map_ordered` (deterministic largest-first slices merged back
// into original function order), so the resulting XIR is byte-identical to the
// sequential result for any worker count.
function stage1_pipeline_optimize_program_selected_parallel(prog: Stage1XirProgram, profile: string, passes: [string]) -> Stage1XirProgram {
    if profile == "debug" then {
        return prog
    }
    if profile != "release" then {
        stage1_opt.fail("unknown profile `" + profile + "` (expected debug or release)")
    }
    when stage1_opt.validate_passes(passes) is {
        Result.ok(value: _) => { }
        Result.error(problem: message) => {
            stage1_opt.fail(message)
        }
    }
    let sel = stage1_opt.pass_selection(passes)
    let allow_float = not stage1_opt.program_touches_fp_env(prog)
    let inline_on = stage1_opt.selected(sel, "inline")
    let mutable current_prog = prog
    let mutable inline_rounds = 0
    let mutable keep_inlining = inline_on
    while keep_inlining and inline_rounds < 8 {
        inline_rounds += 1
        let r = stage1_opt.inline_program_once(current_prog)
        if r.changed then {
            current_prog = r.program
        } else {
            keep_inlining = false
        }
    }
    let fn_count = current_prog.functions.length()
    let policy = stage1_parallel.default_policy()
    let mutable work: [integer] = []
    let mutable wi = 0
    while wi < fn_count {
        work.push(current_prog.functions[wi].xbody.length() + 1)
        wi += 1
    }
    let plan_schedule = stage1_parallel.plan(policy, work)
    let mutable functions: [Stage1XirFunc] = []
    if plan_schedule.workers <= 1 or fn_count < 2 then {
        let mutable i = 0
        while i < fn_count {
            functions.push(stage1_opt.optimize_func_selected(current_prog.functions[i], allow_float, sel))
            i += 1
        }
    } else {
        let (mapped, _exec_schedule) = stage1_parallel.map_ordered(
            policy, work,
            function(f: Stage1XirFunc) -> Stage1XirFunc {
                return stage1_opt.optimize_func_selected(f, allow_float, sel)
            },
            current_prog.functions)
        functions = mapped
    }
    let prog_after_inline = current_prog
    let init_kinds: [Stage1XirScalarKind] = []
    let init_result = stage1_opt.optimize_body_selected(prog_after_inline.init_body, init_kinds, prog_after_inline.init_slots, allow_float, sel)
    let mutable init_body = init_result.body
    let mutable init_slots = prog_after_inline.init_slots
    if stage1_opt.selected(sel, "strength_reduce") then {
        let sr = stage1_opt.strength_reduce_body(init_body, init_kinds)
        if sr.changed then {
            init_body = sr.body
        }
        if sr.fresh_slots > 0 then {
            init_slots = init_slots + sr.fresh_slots
        }
    }
    return Stage1XirProgram(
        functions: functions,
        globals: prog_after_inline.globals,
        global_kinds: prog_after_inline.global_kinds,
        init_slots: init_slots,
        init_body: init_body,
        records: prog_after_inline.records,
        choices: prog_after_inline.choices,
        global_asm: prog_after_inline.global_asm,
        main_name: prog_after_inline.main_name)
}

// ---------------------------------------------------------------- facts JSON (x-stage0-facts-v1)
//
// Pure-X renderer for the Stage 0 facts document schema (`x-stage0-facts-v1`,
// see compiler/lib/ir/xir_facts.ml).  Every field emitted by the Stage 0
// renderer is present with the same name and JSON type, so the selfhost
// suite's `--facts` checks and downstream consumers accept Stage 1 output
// without schema translation.  The renderer is pure: callers pass the input
// and output XIR programs, the pipeline name and pass list, and the scheduler
// plan (see `stage1_pipeline_facts_schedule` / `stage1_parallel`).
//
// Public API:
//   stage1_pipeline_facts_schema() -> string
//       "x-stage0-facts-v1".
//   stage1_pipeline_facts_schedule(input: Stage1XirProgram)
//       -> Stage1ParallelSchedule
//       Work-aware plan over `input.functions` with work = body length + 1
//       (same work estimate as Stage 0 `Xir_pipeline.run_program`).
//   stage1_pipeline_facts_json(source_label, version, build_id,
//       pipeline_name, pass_names, input, output, schedule) -> string
//       Renders the full facts JSON document.
//   stage1_pipeline_facts_json_auto(source_label, version, build_id,
//       pipeline_name, pass_names, input, output) -> string
//       Convenience wrapper computing the schedule with the default policy;
//       per-function facts analysis runs through `stage1_parallel.map_ordered`
//       (real OS worker threads when workers > 1) and the scheduler block
//       reports `executed_threads` and `partitions`.
//   stage1_pipeline_facts_json_auto_with_jobs(..., jobs) -> string
//       Same with an explicit jobs limit (0 = default policy / env / argv).
//   stage1_pipeline_facts_schedule_with_jobs(input, jobs)
//       -> Stage1ParallelSchedule
//       Work-aware plan over `input.functions` (work = body length + 1) with
//       an optional explicit jobs override.
//   stage1_pipeline_optimize_program_selected_parallel(prog, profile, passes)
//       -> Stage1XirProgram
//       Parallel equivalent of `stage1_opt.optimize_program_selected`: same
//       inline fixpoint, then per-function optimization mapped over real OS
//       worker threads when the policy selects workers > 1; byte-identical
//       output to the sequential optimizer.
//   stage1_pipeline_features_of_func(f) -> [string]
//       Stage 0 `Xir_analysis.features_of_func` feature vocabulary (sorted,
//       unique).
//   stage1_pipeline_program_effects(prog) -> {string: Stage1PipelineEffects}
//       Coarse interprocedural may_throw / allocates / syscall facts.

record Stage1PipelineEffects {
    eff_may_throw: boolean,
    eff_allocates: boolean,
    eff_syscall: boolean,
}

function stage1_pipeline_effects_zero() -> Stage1PipelineEffects {
    return Stage1PipelineEffects(eff_may_throw: false, eff_allocates: false, eff_syscall: false)
}

function stage1_pipeline_effects_merge(a: Stage1PipelineEffects, b: Stage1PipelineEffects) -> Stage1PipelineEffects {
    return Stage1PipelineEffects(
        eff_may_throw: a.eff_may_throw or b.eff_may_throw,
        eff_allocates: a.eff_allocates or b.eff_allocates,
        eff_syscall: a.eff_syscall or b.eff_syscall)
}

function stage1_pipeline_effects_equal(a: Stage1PipelineEffects, b: Stage1PipelineEffects) -> boolean {
    return a.eff_may_throw == b.eff_may_throw and a.eff_allocates == b.eff_allocates and a.eff_syscall == b.eff_syscall
}

function stage1_pipeline_effects_all() -> Stage1PipelineEffects {
    return Stage1PipelineEffects(eff_may_throw: true, eff_allocates: true, eff_syscall: true)
}

// ---------------------------------------------------------------- JSON helpers

function stage1_pipeline_hex_digit(value: integer) -> character {
    if value < 10 then {
        return (48 + value) as character
    }
    return (87 + value) as character
}

function stage1_pipeline_json_escape(text: string) -> string {
    let mutable out = new_string_builder()
    let mutable i = 0
    while i < text.length() {
        let ch = text[i]
        let code = ch as integer
        if code == 34 then {
            out.append("\\\"")
        } else if code == 92 then {
            out.append("\\\\")
        } else if code == 10 then {
            out.append("\\n")
        } else if code == 13 then {
            out.append("\\r")
        } else if code == 9 then {
            out.append("\\t")
        } else if code == 8 then {
            out.append("\\b")
        } else if code == 12 then {
            out.append("\\f")
        } else if code < 32 then {
            out.append("\\u00")
            out.append_char(stage1_pipeline_hex_digit((code >> 4) & 15))
            out.append_char(stage1_pipeline_hex_digit(code & 15))
        } else {
            out.append_char(ch)
        }
        i += 1
    }
    return out.to_string()
}

function stage1_pipeline_json_string(text: string) -> string {
    return "\"" + stage1_pipeline_json_escape(text) + "\""
}

function stage1_pipeline_json_bool(value: boolean) -> string {
    if value then {
        return "true"
    }
    return "false"
}

function stage1_pipeline_json_string_list(items: [string]) -> string {
    let mutable out = new_string_builder()
    out.append("[")
    let mutable i = 0
    while i < items.length() {
        if i > 0 then {
            out.append(", ")
        }
        out.append(stage1_pipeline_json_string(items[i]))
        i += 1
    }
    out.append("]")
    return out.to_string()
}

function stage1_pipeline_string_byte_length(text: string) -> integer {
    return bytes.length(bytes.from_string(text))
}

function stage1_pipeline_join_ints(items: [integer]) -> string {
    let mutable out = new_string_builder()
    let mutable i = 0
    while i < items.length() {
        if i > 0 then {
            out.append(",")
        }
        out.append(string(items[i]))
        i += 1
    }
    return out.to_string()
}

function stage1_pipeline_join_strings(items: [string]) -> string {
    let mutable out = new_string_builder()
    let mutable i = 0
    while i < items.length() {
        if i > 0 then {
            out.append(",")
        }
        out.append(items[i])
        i += 1
    }
    return out.to_string()
}

// ---------------------------------------------------------------- features (Stage 0 vocabulary)

function stage1_pipeline_kind_code(kind: Stage1XirScalarKind) -> integer {
    when kind is {
        Stage1XirScalarKind.sk_unknown => { return 0 }
        Stage1XirScalarKind.sk_int => { return 1 }
        Stage1XirScalarKind.sk_float => { return 2 }
        Stage1XirScalarKind.sk_bool => { return 3 }
        Stage1XirScalarKind.sk_char => { return 4 }
    }
    return 0
}

function stage1_pipeline_kind_at_code(kinds: [Stage1XirScalarKind], slot: integer) -> integer {
    if slot >= 0 and slot < kinds.length() then {
        return stage1_pipeline_kind_code(kinds[slot])
    }
    return 0
}

function stage1_pipeline_kind_char(kind: Stage1XirScalarKind) -> character {
    when kind is {
        Stage1XirScalarKind.sk_int => { return 'i' }
        Stage1XirScalarKind.sk_float => { return 'f' }
        Stage1XirScalarKind.sk_bool => { return 'b' }
        Stage1XirScalarKind.sk_char => { return 'c' }
        Stage1XirScalarKind.sk_unknown => { return 'u' }
    }
    return 'u'
}

function stage1_pipeline_is_cmp_op(op: string) -> boolean {
    return op == "==" or op == "!=" or op == "<" or op == "<=" or op == ">" or op == ">="
}

function stage1_pipeline_is_int_arith_op(op: string) -> boolean {
    return op == "+" or op == "-" or op == "*" or op == "/" or op == "%" or op == "&" or op == "|" or op == "^" or op == "<<" or op == ">>"
}

function stage1_pipeline_is_cse_op(op: string) -> boolean {
    return (op == "+" or op == "-" or op == "*" or op == "&" or op == "|" or op == "^" or op == "<<" or op == ">>"
        or op == "==" or op == "!=" or op == "<" or op == "<=" or op == ">" or op == ">=" or op == "and" or op == "or")
}

function stage1_pipeline_is_terminator(instr: Stage1XirInstr) -> boolean {
    when instr is {
        Stage1XirInstr.i_jump(label: _l) => { return true }
        Stage1XirInstr.i_return(value: _v) => { return true }
        Stage1XirInstr.i_throw(src: _s) => { return true }
        Stage1XirInstr.i_rethrow => { return true }
        Stage1XirInstr.i_fail(message: _m) => { return true }
        _ => { return false }
    }
    return false
}

function stage1_pipeline_sorted_unique(items: [string]) -> [string] {
    let mutable out: [string] = []
    let mutable i = 0
    while i < items.length() {
        out.push(items[i])
        i += 1
    }
    let n = out.length()
    let mutable a = 1
    while a < n {
        let cur = out[a]
        let mutable b = a - 1
        while b >= 0 and out[b] > cur {
            out[b + 1] = out[b]
            b -= 1
        }
        out[b + 1] = cur
        a += 1
    }
    let mutable unique: [string] = []
    i = 0
    while i < n {
        if unique.length() == 0 or unique[unique.length() - 1] != out[i] then {
            unique.push(out[i])
        }
        i += 1
    }
    return unique
}

function stage1_pipeline_features_of_func(f: Stage1XirFunc) -> [string] {
    let body = f.xbody
    let kinds = f.xslot_kinds
    let mutable has_int_arith = false
    let mutable has_float_ops = false
    let mutable has_bool_ops = false
    let mutable has_scalar_const = false
    let mutable has_closures = false
    let mutable has_strings = false
    let mutable has_globals = false
    let mutable has_asm = false
    let mutable has_throws = false
    let mutable has_calls = false
    let mutable has_allocations = false
    let mutable has_control_flow = false
    let mutable has_nop = false
    let mutable has_cond_jump = false
    let mutable has_pure_defs = false
    let mutable has_copy_move = false
    let mutable has_cse_candidate = false
    let mutable has_fallthrough_jump = false
    let mutable has_dead_after_terminator = false
    let mutable i = 0
    while i < body.length() {
        let instr = body[i]
        when instr is {
            Stage1XirInstr.i_const_int(payload: _p) => { has_scalar_const = true; has_pure_defs = true }
            Stage1XirInstr.i_const_float_bits(payload: _p) => { has_scalar_const = true; has_pure_defs = true }
            Stage1XirInstr.i_const_bool(payload: _p) => { has_scalar_const = true; has_pure_defs = true }
            Stage1XirInstr.i_const_char(payload: _p) => { has_scalar_const = true; has_pure_defs = true }
            Stage1XirInstr.i_const_unit(dst: _d) => { has_pure_defs = true }
            Stage1XirInstr.i_const_none(dst: _d) => { has_pure_defs = true }
            Stage1XirInstr.i_const_string(payload: _p) => { has_strings = true }
            Stage1XirInstr.i_concat_string(payload: _p) => { has_strings = true }
            Stage1XirInstr.i_to_string_value(payload: _p) => { has_strings = true }
            Stage1XirInstr.i_typed_string_get(payload: _p) => { has_strings = true }
            Stage1XirInstr.i_typed_builder_append_char(payload: _p) => { has_strings = true }
            Stage1XirInstr.i_typed_builder_to_string(payload: _p) => { has_strings = true }
            Stage1XirInstr.i_typed_builder_clear(payload: _p) => { has_strings = true }
            Stage1XirInstr.i_get_global(payload: _p) => { has_globals = true }
            Stage1XirInstr.i_set_global(payload: _p) => { has_globals = true }
            Stage1XirInstr.i_inline_asm(payload: _p) => { has_asm = true }
            Stage1XirInstr.i_call(payload: _p) => { has_calls = true }
            Stage1XirInstr.i_builtin(payload: _p) => { has_calls = true }
            Stage1XirInstr.i_call_closure(payload: _p) => { has_closures = true }
            Stage1XirInstr.i_make_closure(payload: _p) => { has_closures = true }
            Stage1XirInstr.i_box_new(payload: _p) => { has_closures = true }
            Stage1XirInstr.i_box_get(payload: _p) => { has_closures = true }
            Stage1XirInstr.i_box_set(payload: _p) => { has_closures = true }
            Stage1XirInstr.i_method_call(payload: _p) => { has_calls = true }
            Stage1XirInstr.i_throw(src: _s) => { has_throws = true }
            Stage1XirInstr.i_set_throw(src: _s) => { has_throws = true }
            Stage1XirInstr.i_clear_throw => { has_throws = true }
            Stage1XirInstr.i_get_thrown(dst: _d) => { has_throws = true }
            Stage1XirInstr.i_jump_if_throw(label: _l) => { has_throws = true; has_control_flow = true }
            Stage1XirInstr.i_rethrow => { has_throws = true }
            Stage1XirInstr.i_fail(message: _m) => { has_throws = true }
            Stage1XirInstr.i_make_list(payload: _p) => { has_allocations = true }
            Stage1XirInstr.i_make_map(payload: _p) => { has_allocations = true }
            Stage1XirInstr.i_make_tuple(payload: _p) => { has_allocations = true }
            Stage1XirInstr.i_record_new(payload: _p) => { has_allocations = true }
            Stage1XirInstr.i_choice_new(payload: _p) => { has_allocations = true }
            Stage1XirInstr.i_make_range(payload: _p) => { has_allocations = true }
            Stage1XirInstr.i_iter_new(payload: _p) => { has_allocations = true }
            Stage1XirInstr.i_channel_new(dst: _d) => { has_allocations = true }
            Stage1XirInstr.i_slice_get(payload: _p) => { has_allocations = true }
            Stage1XirInstr.i_label(label: _l) => { has_control_flow = true }
            Stage1XirInstr.i_jump(label: _l) => { has_control_flow = true }
            Stage1XirInstr.i_jump_if_false(payload: _p) => { has_control_flow = true; has_cond_jump = true }
            Stage1XirInstr.i_jump_if_true(payload: _p) => { has_control_flow = true; has_cond_jump = true }
            Stage1XirInstr.i_return(value: _v) => { has_control_flow = true }
            Stage1XirInstr.i_nop => { has_nop = true }
            Stage1XirInstr.i_move(payload: p) => {
                has_pure_defs = true
                let kd = stage1_pipeline_kind_at_code(kinds, p.dst)
                let ks = stage1_pipeline_kind_at_code(kinds, p.src)
                if p.dst == p.src or (kd >= 1 and kd <= 4 and kd == ks and p.dst != p.src) then {
                    has_copy_move = true
                }
            }
            _ => { }
        }
        when instr is {
            Stage1XirInstr.i_unary(payload: p) => {
                let kd = stage1_pipeline_kind_at_code(kinds, p.dst)
                let ka = stage1_pipeline_kind_at_code(kinds, p.src)
                if kd == 1 or ka == 1 then {
                    has_int_arith = true
                } else if kd == 2 or ka == 2 then {
                    has_float_ops = true
                } else if kd == 3 or ka == 3 then {
                    has_bool_ops = true
                }
                if stage1_pipeline_is_cse_op(p.op) and (kd == 1 or kd == 3) and (ka == 1 or ka == 3) then {
                    has_cse_candidate = true
                }
            }
            Stage1XirInstr.i_binary(payload: p) => {
                let kd = stage1_pipeline_kind_at_code(kinds, p.dst)
                let ka = stage1_pipeline_kind_at_code(kinds, p.left)
                let kb = stage1_pipeline_kind_at_code(kinds, p.right)
                if kd == 2 or ka == 2 or kb == 2 then {
                    has_float_ops = true
                }
                if kd == 3 or ka == 3 or kb == 3 then {
                    has_bool_ops = true
                }
                if p.op == "and" or p.op == "or" or stage1_pipeline_is_cmp_op(p.op) then {
                    has_bool_ops = true
                }
                if stage1_pipeline_is_int_arith_op(p.op) and (kd == 1 or ka == 1 or kb == 1) then {
                    has_int_arith = true
                }
                if stage1_pipeline_is_cse_op(p.op) and (kd == 1 or kd == 3) and (ka == 1 or ka == 3) and (kb == 1 or kb == 3) then {
                    has_cse_candidate = true
                }
            }
            _ => { }
        }
        i += 1
    }
    // has_fallthrough_jump: Jump a immediately followed by Label b with a == b.
    i = 0
    while i + 1 < body.length() {
        when body[i] is {
            Stage1XirInstr.i_jump(label: a) => {
                when body[i + 1] is {
                    Stage1XirInstr.i_label(label: b) => {
                        if a == b then {
                            has_fallthrough_jump = true
                        }
                    }
                    _ => { }
                }
            }
            _ => { }
        }
        i += 1
    }
    // has_dead_after_terminator: instruction after a terminator before a label.
    let mutable reachable = true
    i = 0
    while i < body.length() {
        let instr = body[i]
        when instr is {
            Stage1XirInstr.i_label(label: _l) => { reachable = true }
            _ => {
                if not reachable then {
                    has_dead_after_terminator = true
                } else if stage1_pipeline_is_terminator(instr) then {
                    reachable = false
                }
            }
        }
        i += 1
    }
    // has_loop: a jump/branch whose target label appears at or before it.
    let mutable labels: {integer: integer} = {}
    i = 0
    while i < body.length() {
        when body[i] is {
            Stage1XirInstr.i_label(label: l) => { maps.set(labels, l, i) }
            _ => { }
        }
        i += 1
    }
    let mutable has_loop = false
    i = 0
    while i < body.length() {
        let mutable target = 0
        let mutable is_jump = false
        when body[i] is {
            Stage1XirInstr.i_jump(label: l) => { target = l; is_jump = true }
            Stage1XirInstr.i_jump_if_false(payload: p) => { target = p.label; is_jump = true }
            Stage1XirInstr.i_jump_if_true(payload: p) => { target = p.label; is_jump = true }
            _ => { }
        }
        if is_jump then {
            when maps.get(labels, target) is {
                Option.some(value: h) => {
                    if h <= i then {
                        has_loop = true
                    }
                }
                Option.none => { }
            }
        }
        i += 1
    }
    let mutable out: [string] = []
    if has_nop then { out.push("has_nop") }
    if has_dead_after_terminator then { out.push("has_dead_after_terminator") }
    if has_fallthrough_jump then { out.push("has_fallthrough_jump") }
    if has_cond_jump then { out.push("has_cond_jump") }
    if has_pure_defs then { out.push("has_pure_defs") }
    if has_scalar_const then { out.push("has_scalar_const") }
    if has_int_arith then { out.push("has_int_arith") }
    if has_float_ops then { out.push("has_float_ops") }
    if has_bool_ops then { out.push("has_bool_ops") }
    if has_closures then { out.push("has_closures") }
    if has_strings then { out.push("has_strings") }
    if has_globals then { out.push("has_globals") }
    if has_asm then { out.push("has_asm") }
    if has_throws then { out.push("has_throws") }
    if has_calls then { out.push("has_calls") }
    if has_allocations then { out.push("has_allocations") }
    if has_control_flow then { out.push("has_control_flow") }
    if has_copy_move then { out.push("has_copy_move") }
    if has_cse_candidate then { out.push("has_cse_candidate") }
    if has_loop then { out.push("has_loop") }
    return stage1_pipeline_sorted_unique(out)
}

// ---------------------------------------------------------------- effects (Stage 0 rules)

function stage1_pipeline_has_prefix(text: string, prefix: string) -> boolean {
    if text.length() < prefix.length() then {
        return false
    }
    return text[from 0 until prefix.length()] == prefix
}

function stage1_pipeline_is_syscall_builtin(name: string) -> boolean {
    return (stage1_pipeline_has_prefix(name, "_runtime_fs_")
        or stage1_pipeline_has_prefix(name, "_runtime_io_")
        or stage1_pipeline_has_prefix(name, "_runtime_os_")
        or stage1_pipeline_has_prefix(name, "_runtime_process_")
        or stage1_pipeline_has_prefix(name, "_runtime_time_")
        or stage1_pipeline_has_prefix(name, "_runtime_thread_")
        or stage1_pipeline_has_prefix(name, "_runtime_sync_")
        or stage1_pipeline_has_prefix(name, "_runtime_net_")
        or stage1_pipeline_has_prefix(name, "_runtime_socket_")
        or stage1_pipeline_has_prefix(name, "_runtime_linux_")
        or stage1_pipeline_has_prefix(name, "_runtime_posix_")
        or stage1_pipeline_has_prefix(name, "_runtime_win_")
        or stage1_pipeline_has_prefix(name, "_runtime_ffi_")
        or stage1_pipeline_has_prefix(name, "_runtime_x86_")
        or stage1_pipeline_has_prefix(name, "_runtime_cpu_")
        or stage1_pipeline_has_prefix(name, "_runtime_crypto_")
        or stage1_pipeline_has_prefix(name, "_runtime_pty_")
        or stage1_pipeline_has_prefix(name, "_runtime_filelock_")
        or stage1_pipeline_has_prefix(name, "_runtime_signal_"))
}

function stage1_pipeline_is_alloc_builtin(name: string) -> boolean {
    return (name == "new_string_builder" or name == "read_stdin_all"
        or name == "argument_string" or name == "clock_seconds")
}

function stage1_pipeline_direct_effects(instr: Stage1XirInstr) -> Stage1PipelineEffects {
    when instr is {
        Stage1XirInstr.i_throw(src: _s) => { return Stage1PipelineEffects(eff_may_throw: true, eff_allocates: false, eff_syscall: false) }
        Stage1XirInstr.i_set_throw(src: _s) => { return Stage1PipelineEffects(eff_may_throw: true, eff_allocates: false, eff_syscall: false) }
        Stage1XirInstr.i_rethrow => { return Stage1PipelineEffects(eff_may_throw: true, eff_allocates: false, eff_syscall: false) }
        Stage1XirInstr.i_fail(message: _m) => { return Stage1PipelineEffects(eff_may_throw: true, eff_allocates: false, eff_syscall: false) }
        Stage1XirInstr.i_call(payload: _p) => { return Stage1PipelineEffects(eff_may_throw: true, eff_allocates: true, eff_syscall: true) }
        Stage1XirInstr.i_call_closure(payload: _p) => { return Stage1PipelineEffects(eff_may_throw: true, eff_allocates: true, eff_syscall: true) }
        Stage1XirInstr.i_method_call(payload: _p) => { return Stage1PipelineEffects(eff_may_throw: true, eff_allocates: true, eff_syscall: true) }
        Stage1XirInstr.i_builtin(payload: p) => {
            return Stage1PipelineEffects(
                eff_may_throw: true,
                eff_allocates: stage1_pipeline_is_alloc_builtin(p.name),
                eff_syscall: stage1_pipeline_is_syscall_builtin(p.name))
        }
        Stage1XirInstr.i_inline_asm(payload: _p) => { return Stage1PipelineEffects(eff_may_throw: true, eff_allocates: false, eff_syscall: true) }
        Stage1XirInstr.i_unary(payload: p) => {
            if p.op == "-" then {
                return Stage1PipelineEffects(eff_may_throw: true, eff_allocates: false, eff_syscall: false)
            }
            return stage1_pipeline_effects_zero()
        }
        Stage1XirInstr.i_binary(payload: _p) => { return Stage1PipelineEffects(eff_may_throw: true, eff_allocates: false, eff_syscall: false) }
        Stage1XirInstr.i_const_string(payload: _p) => { return Stage1PipelineEffects(eff_may_throw: true, eff_allocates: true, eff_syscall: false) }
        Stage1XirInstr.i_concat_string(payload: _p) => { return Stage1PipelineEffects(eff_may_throw: true, eff_allocates: true, eff_syscall: false) }
        Stage1XirInstr.i_to_string_value(payload: _p) => { return Stage1PipelineEffects(eff_may_throw: true, eff_allocates: true, eff_syscall: false) }
        Stage1XirInstr.i_make_list(payload: _p) => { return Stage1PipelineEffects(eff_may_throw: true, eff_allocates: true, eff_syscall: false) }
        Stage1XirInstr.i_make_map(payload: _p) => { return Stage1PipelineEffects(eff_may_throw: true, eff_allocates: true, eff_syscall: false) }
        Stage1XirInstr.i_make_tuple(payload: _p) => { return Stage1PipelineEffects(eff_may_throw: true, eff_allocates: true, eff_syscall: false) }
        Stage1XirInstr.i_record_new(payload: _p) => { return Stage1PipelineEffects(eff_may_throw: true, eff_allocates: true, eff_syscall: false) }
        Stage1XirInstr.i_choice_new(payload: _p) => { return Stage1PipelineEffects(eff_may_throw: true, eff_allocates: true, eff_syscall: false) }
        Stage1XirInstr.i_make_closure(payload: _p) => { return Stage1PipelineEffects(eff_may_throw: true, eff_allocates: true, eff_syscall: false) }
        Stage1XirInstr.i_box_new(payload: _p) => { return Stage1PipelineEffects(eff_may_throw: true, eff_allocates: true, eff_syscall: false) }
        Stage1XirInstr.i_channel_new(dst: _d) => { return Stage1PipelineEffects(eff_may_throw: true, eff_allocates: true, eff_syscall: false) }
        Stage1XirInstr.i_iter_new(payload: _p) => { return Stage1PipelineEffects(eff_may_throw: true, eff_allocates: true, eff_syscall: false) }
        Stage1XirInstr.i_make_range(payload: _p) => { return Stage1PipelineEffects(eff_may_throw: true, eff_allocates: true, eff_syscall: false) }
        Stage1XirInstr.i_slice_get(payload: _p) => { return Stage1PipelineEffects(eff_may_throw: true, eff_allocates: true, eff_syscall: false) }
        Stage1XirInstr.i_typed_builder_append_char(payload: _p) => { return Stage1PipelineEffects(eff_may_throw: true, eff_allocates: true, eff_syscall: false) }
        Stage1XirInstr.i_typed_builder_to_string(payload: _p) => { return Stage1PipelineEffects(eff_may_throw: true, eff_allocates: true, eff_syscall: false) }
        Stage1XirInstr.i_index_get(payload: _p) => { return Stage1PipelineEffects(eff_may_throw: true, eff_allocates: false, eff_syscall: false) }
        Stage1XirInstr.i_index_set(payload: _p) => { return Stage1PipelineEffects(eff_may_throw: true, eff_allocates: false, eff_syscall: false) }
        Stage1XirInstr.i_typed_index_get(payload: _p) => { return Stage1PipelineEffects(eff_may_throw: true, eff_allocates: false, eff_syscall: false) }
        Stage1XirInstr.i_typed_index_set(payload: _p) => { return Stage1PipelineEffects(eff_may_throw: true, eff_allocates: false, eff_syscall: false) }
        Stage1XirInstr.i_typed_string_get(payload: _p) => { return Stage1PipelineEffects(eff_may_throw: true, eff_allocates: false, eff_syscall: false) }
        Stage1XirInstr.i_field_get(payload: _p) => { return Stage1PipelineEffects(eff_may_throw: true, eff_allocates: false, eff_syscall: false) }
        Stage1XirInstr.i_field_set(payload: _p) => { return Stage1PipelineEffects(eff_may_throw: true, eff_allocates: false, eff_syscall: false) }
        Stage1XirInstr.i_typed_field_get(payload: _p) => { return Stage1PipelineEffects(eff_may_throw: true, eff_allocates: false, eff_syscall: false) }
        Stage1XirInstr.i_typed_field_set(payload: _p) => { return Stage1PipelineEffects(eff_may_throw: true, eff_allocates: false, eff_syscall: false) }
        Stage1XirInstr.i_member_get(payload: _p) => { return Stage1PipelineEffects(eff_may_throw: true, eff_allocates: false, eff_syscall: false) }
        Stage1XirInstr.i_member_set(payload: _p) => { return Stage1PipelineEffects(eff_may_throw: true, eff_allocates: false, eff_syscall: false) }
        Stage1XirInstr.i_choice_test(payload: _p) => { return Stage1PipelineEffects(eff_may_throw: true, eff_allocates: false, eff_syscall: false) }
        Stage1XirInstr.i_tuple_get(payload: _p) => { return Stage1PipelineEffects(eff_may_throw: true, eff_allocates: false, eff_syscall: false) }
        Stage1XirInstr.i_box_get(payload: _p) => { return Stage1PipelineEffects(eff_may_throw: true, eff_allocates: false, eff_syscall: false) }
        Stage1XirInstr.i_box_set(payload: _p) => { return Stage1PipelineEffects(eff_may_throw: true, eff_allocates: false, eff_syscall: false) }
        Stage1XirInstr.i_channel_send(payload: _p) => { return Stage1PipelineEffects(eff_may_throw: true, eff_allocates: false, eff_syscall: false) }
        Stage1XirInstr.i_channel_receive(payload: _p) => { return Stage1PipelineEffects(eff_may_throw: true, eff_allocates: false, eff_syscall: false) }
        Stage1XirInstr.i_iter_step(payload: _p) => { return Stage1PipelineEffects(eff_may_throw: true, eff_allocates: false, eff_syscall: false) }
        Stage1XirInstr.i_as_type(payload: _p) => { return Stage1PipelineEffects(eff_may_throw: true, eff_allocates: false, eff_syscall: false) }
        Stage1XirInstr.i_typed_list_length(payload: _p) => { return Stage1PipelineEffects(eff_may_throw: true, eff_allocates: false, eff_syscall: false) }
        Stage1XirInstr.i_typed_builder_clear(payload: _p) => { return Stage1PipelineEffects(eff_may_throw: true, eff_allocates: false, eff_syscall: false) }
        _ => { return stage1_pipeline_effects_zero() }
    }
    return stage1_pipeline_effects_zero()
}

function stage1_pipeline_direct_effects_body(body: [Stage1XirInstr]) -> Stage1PipelineEffects {
    let mutable acc = stage1_pipeline_effects_zero()
    let mutable i = 0
    while i < body.length() {
        acc = stage1_pipeline_effects_merge(acc, stage1_pipeline_direct_effects(body[i]))
        i += 1
    }
    return acc
}

function stage1_pipeline_program_effects(prog: Stage1XirProgram) -> {string: Stage1PipelineEffects} {
    let mutable effects: {string: Stage1PipelineEffects} = {}
    let mutable fi = 0
    while fi < prog.functions.length() {
        let f = prog.functions[fi]
        maps.set(effects, f.xname, stage1_pipeline_direct_effects_body(f.xbody))
        fi += 1
    }
    let mutable changed = true
    let mutable guard = 0
    while changed and guard < 100 {
        changed = false
        guard += 1
        fi = 0
        while fi < prog.functions.length() {
            let f = prog.functions[fi]
            let mutable cur = stage1_pipeline_effects_zero()
            when maps.get(effects, f.xname) is {
                Option.some(value: e) => { cur = e }
                Option.none => { }
            }
            let mutable merged = cur
            let mutable ii = 0
            while ii < f.xbody.length() {
                when f.xbody[ii] is {
                    Stage1XirInstr.i_call(payload: p) => {
                        let mutable ext = stage1_pipeline_effects_all()
                        when maps.get(effects, p.name) is {
                            Option.some(value: e) => { ext = e }
                            Option.none => { }
                        }
                        merged = stage1_pipeline_effects_merge(merged, ext)
                    }
                    _ => { }
                }
                ii += 1
            }
            if not stage1_pipeline_effects_equal(merged, cur) then {
                maps.set(effects, f.xname, merged)
                changed = true
            }
            fi += 1
        }
    }
    return effects
}

function stage1_pipeline_effects_of_body(effects: {string: Stage1PipelineEffects}, body: [Stage1XirInstr]) -> Stage1PipelineEffects {
    let mutable acc = stage1_pipeline_effects_zero()
    let mutable i = 0
    while i < body.length() {
        let instr = body[i]
        acc = stage1_pipeline_effects_merge(acc, stage1_pipeline_direct_effects(instr))
        when instr is {
            Stage1XirInstr.i_call(payload: p) => {
                let mutable ext = stage1_pipeline_effects_all()
                when maps.get(effects, p.name) is {
                    Option.some(value: e) => { ext = e }
                    Option.none => { }
                }
                acc = stage1_pipeline_effects_merge(acc, ext)
            }
            _ => { }
        }
        i += 1
    }
    return acc
}

// ---------------------------------------------------------------- facts rendering

function stage1_pipeline_facts_schema() -> string {
    return "x-stage0-facts-v1"
}

function stage1_pipeline_facts_schedule_with_jobs(input: Stage1XirProgram, jobs: integer) -> Stage1ParallelSchedule {
    let mutable work: [integer] = []
    let mutable i = 0
    while i < input.functions.length() {
        work.push(input.functions[i].xbody.length() + 1)
        i += 1
    }
    let base = stage1_parallel.default_policy()
    let policy = stage1_parallel.policy_with_jobs(base, jobs)
    return stage1_parallel.plan(policy, work)
}

function stage1_pipeline_facts_schedule(input: Stage1XirProgram) -> Stage1ParallelSchedule {
    return stage1_pipeline_facts_schedule_with_jobs(input, 0)
}

function stage1_pipeline_find_func(prog: Stage1XirProgram, name: string) -> Option<Stage1XirFunc> {
    let mutable i = 0
    while i < prog.functions.length() {
        if prog.functions[i].xname == name then {
            return Option.some(value: prog.functions[i])
        }
        i += 1
    }
    return Option.none
}

// Mirrors Stage 0 `Xir_pipeline.func_signature`: SHA-256 of the function dump
// followed by the slot-kind signature line.
function stage1_pipeline_func_signature(f: Stage1XirFunc) -> string {
    let mutable kinds_text = new_string_builder()
    let mutable i = 0
    while i < f.xslot_kinds.length() {
        kinds_text.append_char(stage1_pipeline_kind_char(f.xslot_kinds[i]))
        i += 1
    }
    kinds_text.append("|")
    kinds_text.append_char(stage1_pipeline_kind_char(f.xret_kind))
    kinds_text.append("|cap=")
    kinds_text.append(string(f.xcapture_count))
    kinds_text.append("|naked=")
    if f.xnaked then {
        kinds_text.append("true")
    } else {
        kinds_text.append("false")
    }
    kinds_text.append("|params=")
    kinds_text.append(stage1_pipeline_join_ints(f.xparams))
    kinds_text.append("|names=")
    kinds_text.append(stage1_pipeline_join_strings(f.xparam_names))
    kinds_text.append("\n")
    let dump = stage1_xir.dump_function(f)
    return sha256.hex(bytes.from_string(dump + kinds_text.to_string()))
}

function stage1_pipeline_facts_pass_json(name: string, before_hash: string, after_hash: string, instructions_before: integer, instructions_after: integer) -> string {
    let changed = before_hash != after_hash
    let mutable out = new_string_builder()
    out.append("{{\"name\":")
    out.append(stage1_pipeline_json_string(name))
    out.append(",\"status\":\"ran\",\"reason\":null,\"changed\":")
    out.append(stage1_pipeline_json_bool(changed))
    out.append(",\"required_change\":false,\"verified\":true,\"gates\":[],\"active_gates\":[],\"before_sha256\":")
    out.append(stage1_pipeline_json_string(before_hash))
    out.append(",\"after_sha256\":")
    out.append(stage1_pipeline_json_string(after_hash))
    out.append(",\"instructions_before\":")
    out.append(string(instructions_before))
    out.append(",\"instructions_after\":")
    out.append(string(instructions_after))
    out.append("}}")
    return out.to_string()
}

function stage1_pipeline_facts_function_json(source_label: string, before: Stage1XirFunc, after: Stage1XirFunc, pass_names: [string], effects: {string: Stage1PipelineEffects}) -> string {
    let before_hash = stage1_pipeline_func_signature(before)
    let after_hash = stage1_pipeline_func_signature(after)
    let features_before = stage1_pipeline_features_of_func(before)
    let features_after = stage1_pipeline_features_of_func(after)
    let before_bytes = stage1_pipeline_string_byte_length(stage1_xir.dump_function(before))
    let after_bytes = stage1_pipeline_string_byte_length(stage1_xir.dump_function(after))
    let mutable eff = stage1_pipeline_effects_all()
    when maps.get(effects, after.xname) is {
        Option.some(value: e) => { eff = e }
        Option.none => { }
    }
    let mutable out = new_string_builder()
    out.append("    {{\n")
    out.append("      \"name\": ")
    out.append(stage1_pipeline_json_string(after.xname))
    out.append(",\n      \"at\": ")
    out.append(stage1_pipeline_json_string(source_label + ":" + string(after.xpos.line)))
    out.append(",\n      \"line\": ")
    out.append(string(after.xpos.line))
    out.append(",\n      \"column\": ")
    out.append(string(after.xpos.column))
    out.append(",\n      \"params\": ")
    out.append(string(after.xparams.length()))
    out.append(",\n      \"slots\": ")
    out.append(string(after.xnslots))
    out.append(",\n      \"features_before\": ")
    out.append(stage1_pipeline_json_string_list(features_before))
    out.append(",\n      \"features_after\": ")
    out.append(stage1_pipeline_json_string_list(features_after))
    out.append(",\n      \"ir_before\": ")
    out.append(string(before.xbody.length()))
    out.append(",\n      \"ir_after\": ")
    out.append(string(after.xbody.length()))
    out.append(",\n      \"ir_instructions_before\": ")
    out.append(string(before.xbody.length()))
    out.append(",\n      \"ir_instructions_after\": ")
    out.append(string(after.xbody.length()))
    out.append(",\n      \"ir_bytes_before\": ")
    out.append(string(before_bytes))
    out.append(",\n      \"ir_bytes_after\": ")
    out.append(string(after_bytes))
    out.append(",\n      \"code_bytes\": null,\n      \"may_throw\": ")
    out.append(stage1_pipeline_json_bool(eff.eff_may_throw))
    out.append(",\n      \"allocates\": ")
    out.append(stage1_pipeline_json_bool(eff.eff_allocates))
    out.append(",\n      \"syscall\": ")
    out.append(stage1_pipeline_json_bool(eff.eff_syscall))
    out.append(",\n      \"passes\": [\n")
    let mutable pi = 0
    while pi < pass_names.length() {
        if pi > 0 then {
            out.append(",\n")
        }
        out.append("        ")
        out.append(stage1_pipeline_facts_pass_json(
            pass_names[pi], before_hash, after_hash,
            before.xbody.length(), after.xbody.length()))
        pi += 1
    }
    if pass_names.length() > 0 then {
        out.append("\n")
    }
    out.append("      ]\n    }}")
    return out.to_string()
}

function stage1_pipeline_facts_render_function(source_label: string, input: Stage1XirProgram, after: Stage1XirFunc, pass_names: [string], effects: {string: Stage1PipelineEffects}) -> string {
    let mutable before = after
    when stage1_pipeline_find_func(input, after.xname) is {
        Option.some(value: b) => { before = b }
        Option.none => { }
    }
    return stage1_pipeline_facts_function_json(source_label, before, after, pass_names, effects)
}

function stage1_pipeline_facts_document(
    source_label: string,
    version: string,
    build_id: string,
    pipeline_name: string,
    pass_names: [string],
    input: Stage1XirProgram,
    output: Stage1XirProgram,
    schedule: Stage1ParallelSchedule,
    function_jsons: [string],
    init_eff: Stage1PipelineEffects) -> string {
    let mutable before_total = input.init_body.length()
    let mutable i = 0
    while i < input.functions.length() {
        before_total += input.functions[i].xbody.length()
        i += 1
    }
    let mutable after_total = output.init_body.length()
    i = 0
    while i < output.functions.length() {
        after_total += output.functions[i].xbody.length()
        i += 1
    }
    let mutable order_names: [string] = []
    i = 0
    while i < schedule.largest_first_order.length() {
        let idx = schedule.largest_first_order[i]
        if idx >= 0 and idx < input.functions.length() then {
            order_names.push(input.functions[idx].xname)
        }
        i += 1
    }
    let mutable out = new_string_builder()
    out.append("{{\n")
    out.append("  \"x_stage0_facts\": 1,\n")
    out.append("  \"schema\": \"x-stage0-facts-v1\",\n")
    out.append("  \"compiler\": {{\"name\": \"x\", \"version\": ")
    out.append(stage1_pipeline_json_string(version))
    out.append(", \"stage\": 1, \"build_id\": ")
    out.append(stage1_pipeline_json_string(build_id))
    out.append("}},\n")
    out.append("  \"source\": ")
    out.append(stage1_pipeline_json_string(source_label))
    out.append(",\n")
    out.append("  \"pipeline\": {{\"name\": ")
    out.append(stage1_pipeline_json_string(pipeline_name))
    out.append(", \"passes\": ")
    out.append(stage1_pipeline_json_string_list(pass_names))
    out.append("}},\n")
    out.append("  \"scheduler\": {{\n")
    out.append("    \"workers\": ")
    out.append(string(schedule.workers))
    out.append(",\n    \"total_work\": ")
    out.append(string(schedule.total_work))
    out.append(",\n    \"parallel\": ")
    out.append(stage1_pipeline_json_bool(schedule.parallel))
    out.append(",\n    \"executed_threads\": ")
    out.append(string(schedule.executed_threads))
    out.append(",\n    \"partitions\": ")
    out.append(string(schedule.partitions))
    out.append(",\n    \"parallel_quantum\": ")
    out.append(string(schedule.parallel_quantum))
    out.append(",\n    \"thread_cutoff\": ")
    out.append(string(schedule.thread_cutoff))
    out.append(",\n    \"small_program_work\": ")
    out.append(string(schedule.small_program_work))
    out.append(",\n    \"largest_first_order\": ")
    out.append(stage1_pipeline_json_string_list(order_names))
    out.append("\n  }},\n")
    out.append("  \"program\": {{\n")
    out.append("    \"functions\": ")
    out.append(string(input.functions.length()))
    out.append(",\n    \"instructions_before\": ")
    out.append(string(before_total))
    out.append(",\n    \"instructions_after\": ")
    out.append(string(after_total))
    out.append(",\n    \"global_init_instructions_before\": ")
    out.append(string(input.init_body.length()))
    out.append(",\n    \"global_init_instructions_after\": ")
    out.append(string(output.init_body.length()))
    out.append("\n  }},\n")
    out.append("  \"functions\": [\n")
    i = 0
    while i < function_jsons.length() {
        if i > 0 then {
            out.append(",\n")
        }
        out.append(function_jsons[i])
        i += 1
    }
    if function_jsons.length() > 0 then {
        out.append("\n")
    }
    out.append("  ],\n")
    out.append("  \"global_init\": {{\n")
    out.append("    \"ir_instructions_before\": ")
    out.append(string(input.init_body.length()))
    out.append(",\n    \"ir_instructions_after\": ")
    out.append(string(output.init_body.length()))
    out.append(",\n    \"may_throw\": ")
    out.append(stage1_pipeline_json_bool(init_eff.eff_may_throw))
    out.append(",\n    \"allocates\": ")
    out.append(stage1_pipeline_json_bool(init_eff.eff_allocates))
    out.append(",\n    \"syscall\": ")
    out.append(stage1_pipeline_json_bool(init_eff.eff_syscall))
    out.append(",\n    \"passes\": []\n  }}\n}}\n")
    return out.to_string()
}

function stage1_pipeline_facts_json(
    source_label: string,
    version: string,
    build_id: string,
    pipeline_name: string,
    pass_names: [string],
    input: Stage1XirProgram,
    output: Stage1XirProgram,
    schedule: Stage1ParallelSchedule) -> string {
    let effects = stage1_pipeline_program_effects(output)
    let init_eff = stage1_pipeline_effects_of_body(effects, output.init_body)
    let mutable function_jsons: [string] = []
    let mutable i = 0
    while i < output.functions.length() {
        function_jsons.push(stage1_pipeline_facts_render_function(source_label, input, output.functions[i], pass_names, effects))
        i += 1
    }
    return stage1_pipeline_facts_document(source_label, version, build_id, pipeline_name, pass_names, input, output, schedule, function_jsons, init_eff)
}

// Renders the facts document while running the per-function analysis on the
// parallel scheduler (real OS worker threads when the explicit jobs limit or
// the policy selects workers > 1).  The scheduler block reports the execution
// statistics observed from that run (`executed_threads`, `partitions`)
// together with the Stage 0 compatible plan fields (`workers`, `total_work`,
// `parallel`, `largest_first_order`).
function stage1_pipeline_facts_json_auto_with_jobs(
    source_label: string,
    version: string,
    build_id: string,
    pipeline_name: string,
    pass_names: [string],
    input: Stage1XirProgram,
    output: Stage1XirProgram,
    jobs: integer) -> string {
    let effects = stage1_pipeline_program_effects(output)
    let init_eff = stage1_pipeline_effects_of_body(effects, output.init_body)
    let input_schedule = stage1_pipeline_facts_schedule_with_jobs(input, jobs)
    let base = stage1_parallel.default_policy()
    let policy = stage1_parallel.policy_with_jobs(base, jobs)
    let fn_count = output.functions.length()
    let mutable work: [integer] = []
    let mutable wi = 0
    while wi < fn_count {
        work.push(output.functions[wi].xbody.length() + 1)
        wi += 1
    }
    let (function_jsons, exec_schedule) = stage1_parallel.map_ordered(
        policy, work,
        function(f: Stage1XirFunc) -> string {
            return stage1_pipeline_facts_render_function(source_label, input, f, pass_names, effects)
        },
        output.functions)
    let display = Stage1ParallelSchedule(
        workers: exec_schedule.workers,
        total_work: input_schedule.total_work,
        largest_first_order: input_schedule.largest_first_order,
        parallel: exec_schedule.parallel,
        parallel_quantum: exec_schedule.parallel_quantum,
        thread_cutoff: exec_schedule.thread_cutoff,
        small_program_work: exec_schedule.small_program_work,
        executed_threads: exec_schedule.executed_threads,
        partitions: exec_schedule.partitions)
    return stage1_pipeline_facts_document(source_label, version, build_id, pipeline_name, pass_names, input, output, display, function_jsons, init_eff)
}

function stage1_pipeline_facts_json_auto(
    source_label: string,
    version: string,
    build_id: string,
    pipeline_name: string,
    pass_names: [string],
    input: Stage1XirProgram,
    output: Stage1XirProgram) -> string {
    return stage1_pipeline_facts_json_auto_with_jobs(source_label, version, build_id, pipeline_name, pass_names, input, output, 0)
}
