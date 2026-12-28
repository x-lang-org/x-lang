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

import stage1_hir
import stage1_hir_lower
import stage1_lir
import stage1_mir
import stage1_mir_lower
import stage1_mir_opt
import stage1_mir_ssa
import stage1_mir_ssa_lower
import stage1_mir_ssa_opt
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
