// X stage1 self-hosting compiler: frontend/lowering/codegen driver
// (module stage1_driver)
//
// A from-scratch X port of compiler/lib/driver.ml (`parse_source`,
// `lower_source`, `compile_to_c`) plus the diagnostic formatting of
// compiler/bin/x.ml `report_error`.  The pipeline is:
//
//   source -> stage1_parser_parse
//          -> stage1_stdlib_loader_load_imports
//          -> stage1_interface_check_program
//          -> stage1_lower_lower_program_result
//          -> stage1_codegen_emit_program
//
// Public API:
//   stage1_driver_compile_source(source) -> Result<string, Stage1DriverError>
//       Full pipeline returning the emitted C23 translation unit.
//   stage1_driver_emit_c_file(source) -> Result<string, Stage1DriverError>
//       Alias of compile_source (CLI-friendly name).
//   stage1_driver_lower_source(source) -> Result<Stage1XirProgram, Stage1DriverError>
//       Parse + load imports + interface check + lower (no codegen); used by
//       the `xir` command exactly like OCaml `Driver.lower_source`.
//   stage1_driver_format_error(file, source, err) -> string
//       Formats an error like bin/x.ml `report_error`:
//         file:line:col: error: message
//           <source line>
//           <spaces>^
//       (all lines end with LF).  Errors without a position (line <= 0, for
//       example a codegen invariant failure) format like the OCaml driver's
//       `Failure` path: `file: error: message\n`.
//
// Every stage returns or throws its own error record; the driver folds them
// into Stage1DriverError(message, line, column).  Parser/loader/lower errors
// carry 1-based line and column; codegen errors have no source position.
//
// FTLC middle-end pipeline API (see the "FTLC pipeline driver API" section):
//   stage1_driver_pipeline_resolve(spec) -> Result<string, string>
//   stage1_driver_pipeline_compile(source, extra_dirs, pipeline, profile)
//       -> Result<Stage1DriverPipelineResult, Stage1DriverError>
//   stage1_driver_pipeline_compile_ast(program, pipeline, profile)
//   stage1_driver_lower_source_with_pipeline(source, extra_dirs, pipeline, profile)
//   stage1_driver_compile_source_with_pipeline(source, extra_dirs, pipeline, profile)
//   stage1_driver_facts_json(source, source_label, extra_dirs, pipeline, profile)
//   stage1_driver_cache_compile(source, extra_dirs, pipeline, profile,
//       cache_root, cache_kind, use_cache)
//       -> Result<Stage1DriverCacheCompileResult, Stage1DriverError>
//   stage1_driver_diff_opt_source(source, source_label, extra_dirs, pipeline,
//       cc, cflags, target, prog_args) -> Result<Stage1DriverDiffOptResult, ...>
//   stage1_driver_parse_diff_opt_args(args) -> Stage1DriverDiffOptArgs
//   stage1_driver_diff_opt_run(args) -> Stage1DriverDiffOptOutput
//   stage1_driver_diff_opt_render_human(result) / _render_json(result)
//   stage1_driver_load_program(source, extra_dirs)
// The `--pipeline` spec accepts legacy/none/off, debug, release/xir-opt/
// default/gated/all, opt, mir, mir-opt, ssa, hir, hir-release, or a
// comma-separated pass list (stage0 names local_const_fold/dead_pure map to
// const_fold/dce).  `profile` is "", "debug" or "release"; "debug" keeps
// unoptimized XIR, "release" forces release optimization, "" follows the
// pipeline spec.  `Stage1DriverBuildArgs` / `Stage1DriverRunArgs` carry the
// parsed `--pipeline`, `--facts`, `--cache`/`--no-cache`, `-j/--jobs`,
// `--debug`/`--release` fields for the CLI in stage1_main.x.

module stage1_driver

import bytes
import errors
import filesystem
import floattext
import maps
import math
import os
import path
import process
import stage1_ast
import stage1_backend_api
import stage1_cache
import stage1_codegen
import stage1_hir
import stage1_interface_check
import stage1_layout
import stage1_lexer
import stage1_lower
import stage1_opt
import stage1_parser
import stage1_pipeline
import stage1_stdlib_loader
import stage1_token
import stage1_xir
import strings

record Stage1DriverError {
    message: string,
    line: integer,
    column: integer,
    phase: string,
}

// Constructor defaults: phase "" lets the Xdiag classifier fall back to
// XINT999/internal exactly like Xdiag.error_diag without ~phase.
function stage1_driver_error(message: string, line: integer, column: integer) -> Stage1DriverError {
    return Stage1DriverError(message: message, line: line, column: column, phase: "")
}

function stage1_driver_error_phase(message: string, line: integer, column: integer, phase: string) -> Stage1DriverError {
    return Stage1DriverError(message: message, line: line, column: column, phase: phase)
}

// ---------------------------------------------------------------- formatting

// Compose the user-facing diagnostic text matching bin/x.ml `report_error`
// (CRLF-free; CLI callers write the returned bytes verbatim to stderr).
function stage1_driver_format_error(file: string, source: string, err: Stage1DriverError) -> string {
    let mutable out = new_string_builder()
    if err.line >= 1 then {
        out.append(file)
        out.append(":")
        out.append(string(err.line))
        out.append(":")
        out.append(string(err.column))
        out.append(": error: ")
        out.append(err.message)
        out.append("\n")
        let lines = strings.split(source, "\n")
        if err.line <= lines.length() then {
            let line = lines[err.line - 1]
            out.append("  ")
            out.append(line)
            out.append("\n")
            // bin/x.ml: max 0 (col - 1), clamped to String.length line where
            // String.length counts UTF-8 bytes.
            let mutable prefix_len = err.column - 1
            if prefix_len < 0 then {
                prefix_len = 0
            }
            let line_bytes = bytes.length(bytes.from_string(line))
            if prefix_len > line_bytes then {
                prefix_len = line_bytes
            }
            out.append("  ")
            out.append(strings.repeat(" ", prefix_len))
            out.append("^\n")
        }
    } else {
        out.append(file)
        out.append(": error: ")
        out.append(err.message)
        out.append("\n")
    }
    return out.to_string()
}

// ---------------------------------------------------------------- pipeline

// Parse, load imported modules, check interfaces and lower to XIR.
// Mirrors OCaml `Driver.lower_source`.
function stage1_driver_lower_source_with_dirs(source: string, extra_dirs: [string]) -> Result<Stage1XirProgram, Stage1DriverError> {
    when stage1_parser_parse(source) is {
        Result.ok(value: program) => {
            when stage1_stdlib_loader_load_imports_result_with_dirs(program, extra_dirs) is {
                Result.ok(value: loaded) => {
                    when stage1_interface_check_program(loaded) is {
                        Result.ok(value: _) => {
                            when stage1_lower_lower_program_result(loaded) is {
                                Result.ok(value: xir) => {
                                    return Result.ok(value: xir)
                                }
                                Result.error(problem: e) => {
                                    return Result.error(problem: stage1_driver_error_phase(
                                        e.message,
                                        e.line,
                                        e.column,
                                        "lower"))
                                }
                            }
                        }
                        Result.error(problem: e) => {
                            return Result.error(problem: stage1_driver_error_phase(
                                e.message,
                                e.line,
                                e.column,
                                "interface"))
                        }
                    }
                }
                Result.error(problem: e) => {
                    return Result.error(problem: stage1_driver_error_phase(
                        e.message,
                        e.line,
                        e.column,
                        "load"))
                }
            }
        }
        Result.error(problem: e) => {
            return Result.error(problem: stage1_driver_error_phase(
                e.message,
                e.line,
                e.column,
                "parse"))
        }
    }
    return Result.error(problem: stage1_driver_error("unreachable", 0, 0))
}

function stage1_driver_lower_source(source: string) -> Result<Stage1XirProgram, Stage1DriverError> {
    let mutable extra: [string] = []
    return stage1_driver_lower_source_with_dirs(source, extra)
}

// Parse, load imports, check interfaces, lower and emit the C23 translation
// unit.  Mirrors OCaml `Driver.compile_to_c`.
function stage1_driver_compile_source(source: string) -> Result<string, Stage1DriverError> {
    when stage1_driver_lower_source(source) is {
        Result.ok(value: xir) => {
            try {
                let c = stage1_codegen_emit_program(xir)
                return Result.ok(value: c)
            } catch err: Stage1CodegenError {
                return Result.error(problem: stage1_driver_error(err.message, 0, 0))
            }
        }
        Result.error(problem: e) => {
            return Result.error(problem: e)
        }
    }
    return Result.error(problem: stage1_driver_error("unreachable", 0, 0))
}

// Alias with an explicit `--emit-c` flavour for CLI callers.
function stage1_driver_emit_c_file(source: string) -> Result<string, Stage1DriverError> {
    return stage1_driver_compile_source(source)
}

// Emit C23 text from an already-lowered program (used by `x build` so the
// frontend runs once even when both XIR and C are requested).
function stage1_driver_codegen(xir: Stage1XirProgram) -> Result<string, Stage1DriverError> {
    try {
        return Result.ok(value: stage1_codegen_emit_program(xir))
    } catch err: Stage1CodegenError {
        return Result.error(problem: stage1_driver_error(err.message, 0, 0))
    }
    return Result.error(problem: stage1_driver_error("unreachable", 0, 0))
}

// ---------------------------------------------------------------- FTLC pipeline driver API
//
// Pure-X entry points for the layered middle-end pipeline (HIR -> MIR -> SSA
// -> LIR -> XIR) and the XIR release optimizer, exposed for the CLI in
// `stage1_main.x`:
//
//   stage1_driver_pipeline_resolve(spec) -> Result<string, string>
//       Canonicalize a `--pipeline` spec: legacy/none/off, debug, release/
//       xir-opt/default/gated/all, opt, mir, mir-opt, ssa, hir, hir-release,
//       or a comma-separated list of pass names (stage0 names
//       `local_const_fold`/`dead_pure` map to `const_fold`/`dce`).
//   stage1_driver_pipeline_compile(source, extra_dirs, pipeline, profile)
//       -> Result<Stage1DriverPipelineResult, Stage1DriverError>
//       Full frontend + middle-end pipeline.  `profile` is "", "debug" or
//       "release"; "debug" forces unoptimized XIR, "release" forces release
//       optimization, "" follows the pipeline spec.
//   stage1_driver_compile_source_with_pipeline(source, extra_dirs, pipeline,
//       profile) -> Result<string, Stage1DriverError>
//       Same pipeline followed by C23 codegen.
//   stage1_driver_facts_json(source, source_label, extra_dirs, pipeline,
//       profile) -> Result<string, Stage1DriverError>
//       Per-function pipeline facts JSON (`x-stage0-facts-v1` schema, rendered by
//       stage1_pipeline_facts_json_auto for stage0 parity).  The scheduler block
//       records workers/parallel/executed_threads/partitions from the real run.
//   stage1_driver_facts_json_with_jobs(..., jobs) -> same with explicit jobs.
//   stage1_driver_cache_compile(source, extra_dirs, pipeline, profile,
//       cache_root, cache_kind, use_cache)
//       -> Result<Stage1DriverCacheCompileResult, Stage1DriverError>
//       Backend-aware artifact cache over `stage1_cache` (key includes source
//       SHA-256, canonical pipeline, profile, target, backend tag, release
//       flag, GC kind and flags).  `c_text` carries the artifact text for
//       text backends ("legacy-c", "llvm", "xir"); binary "native" images use
//       `stage1_driver_cache_compile_backend`.  Explicit `-a` (force rebuild)
//       bypasses the lookup and refreshes the entry with status
//       "miss (forced)".
//   stage1_driver_cache_compile_backend(source, extra_dirs, pipeline, profile,
//       cache_root, cache_kind, use_cache, backend_tag, is_release, gc_kind,
//       force_rebuild) -> Result<Stage1DriverCacheBackendResult, ...>
//       Explicit backend-aware cache entry point: caches/reuses the artifact
//       of `backend_tag` ("native" raw executable image bytes, "llvm" IR
//       text, "xir" dumped XIR text, or "legacy-c" C23 text) and never mixes
//       backends or writes C23 text for Native/LLVM targets.
//   stage1_driver_diff_opt_source(...) / stage1_driver_diff_opt_run(args)
//       Compile debug (unoptimized XIR, C -O0) and release (release XIR,
//       C -O3), run both and compare exit code/stdout/stderr.
//
// `stage1_driver_load_program(source, extra_dirs)` exposes the parse +
// import-load + interface-check frontend stage.

record Stage1DriverPipelineResult {
    xir: Stage1XirProgram,
    pipeline_name: string,
    profile: string,
    passes: [string],
    optimized: boolean,
    notes: [string],
    input_instructions: integer,
    output_instructions: integer,
}

record Stage1DriverCacheCompileResult {
    c_text: string,
    status: string,
    key: string,
    message: string,
}

record Stage1DriverCacheBackendResult {
    artifact: Bytes,
    artifact_text: string,
    is_text: boolean,
    status: string,
    key: string,
    message: string,
    backend_tag: string,
    release: boolean,
    gc_kind: string,
}

record Stage1DriverRunCapture {
    exit_code: integer,
    stdout: string,
    stderr: string,
}

record Stage1DriverDiffOptResult {
    ok: boolean,
    file: string,
    stage: string,
    message: string,
    debug_exit: integer,
    release_exit: integer,
    debug_stdout: string,
    release_stdout: string,
    debug_stderr: string,
    release_stderr: string,
    match_exit: boolean,
    match_stdout: boolean,
    match_stderr: boolean,
    debug_pipeline: string,
    release_pipeline: string,
    debug_c_bytes: integer,
    release_c_bytes: integer,
}

record Stage1DriverDiffOptArgs {
    input: string,
    has_input: boolean,
    json: boolean,
    cc: string,
    cflags: string,
    includes: [string],
    pipeline: string,
    prog_args: [string],
    help: boolean,
    error: string,
}

record Stage1DriverDiffOptOutput {
    text: string,
    exit_code: integer,
    ok: boolean,
    to_stderr: boolean,
}

function stage1_driver_pipeline_map_pass(name: string) -> string {
    if name == "local_const_fold" then {
        return "const_fold"
    }
    if name == "dead_pure" then {
        return "dce"
    }
    let mutable one: [string] = [name]
    when stage1_opt.validate_passes(one) is {
        Result.ok(value: _) => { return name }
        Result.error(problem: _) => { return "" }
    }
    return ""
}

// Canonicalize a `--pipeline` spec.  Returns "legacy", "debug", "release",
// "opt", "mir", "mir-opt", "ssa", "hir", "hir-release" or "passes:<a,b,c>".
function stage1_driver_pipeline_resolve(spec: string) -> Result<string, string> {
    let raw = strings.trim(spec)
    let lower = strings.to_lower(raw)
    if lower == "" or lower == "legacy" or lower == "none" or lower == "off" then {
        return Result.ok(value: "legacy")
    }
    if lower == "debug" then {
        return Result.ok(value: "debug")
    }
    if lower == "release" or lower == "xir-opt" or lower == "default" or lower == "gated" or lower == "all" or lower == "xir" then {
        return Result.ok(value: "release")
    }
    if lower == "opt" then {
        return Result.ok(value: "opt")
    }
    if lower == "mir" then {
        return Result.ok(value: "mir")
    }
    if lower == "mir-opt" then {
        return Result.ok(value: "mir-opt")
    }
    if lower == "ssa" then {
        return Result.ok(value: "ssa")
    }
    if lower == "hir" then {
        return Result.ok(value: "hir")
    }
    if lower == "hir-release" then {
        return Result.ok(value: "hir-release")
    }
    let parts = strings.split(lower, ",")
    let mutable mapped: [string] = []
    let mutable i = 0
    while i < parts.length() {
        let part = strings.trim(parts[i])
        if part != "" then {
            let mapped_name = stage1_driver_pipeline_map_pass(part)
            if mapped_name == "" then {
                return Result.error(problem: "unknown pipeline pass `" + part + "` (known: " + stage1_opt.pass_names_text() + "; or legacy, debug, release, mir, mir-opt, ssa, hir, hir-release)")
            }
            mapped.push(mapped_name)
        }
        i += 1
    }
    if mapped.length() == 0 then {
        return Result.error(problem: "empty pipeline name (accepted: legacy, debug, release, mir, mir-opt, ssa, hir, hir-release, or a comma-separated pass list)")
    }
    let mutable joined = ""
    let mutable j = 0
    while j < mapped.length() {
        if j > 0 then {
            joined = joined + ","
        }
        joined = joined + mapped[j]
        j += 1
    }
    return Result.ok(value: "passes:" + joined)
}

function stage1_driver_pipeline_pass_list(canonical: string) -> [string] {
    let mutable out: [string] = []
    if not strings.starts_with(canonical, "passes:") then {
        return out
    }
    when strings.cut_prefix(canonical, "passes:") is {
        Option.some(value: rest) => {
            let parts = strings.split(rest, ",")
            let mutable i = 0
            while i < parts.length() {
                if parts[i] != "" then {
                    out.push(parts[i])
                }
                i += 1
            }
        }
        Option.none => { }
    }
    return out
}

function stage1_driver_count_instructions(xir: Stage1XirProgram) -> integer {
    let mutable total = xir.init_body.length()
    let mutable i = 0
    while i < xir.functions.length() {
        total += xir.functions[i].xbody.length()
        i += 1
    }
    return total
}

// Parse, load imported modules and check interfaces; returns the loaded AST.
function stage1_driver_load_program(source: string, extra_dirs: [string]) -> Result<Stage1AstProgram, Stage1DriverError> {
    when stage1_parser.parse(source) is {
        Result.ok(value: program) => {
            when stage1_stdlib_loader.load_imports_result_with_dirs(program, extra_dirs) is {
                Result.ok(value: loaded) => {
                    when stage1_interface_check.program(loaded) is {
                        Result.ok(value: _) => {
                            return Result.ok(value: loaded)
                        }
                        Result.error(problem: e) => {
                            return Result.error(problem: stage1_driver_error_phase(e.message, e.line, e.column, "interface"))
                        }
                    }
                }
                Result.error(problem: e) => {
                    return Result.error(problem: stage1_driver_error_phase(e.message, e.line, e.column, "load"))
                }
            }
        }
        Result.error(problem: e) => {
            return Result.error(problem: stage1_driver_error_phase(e.message, e.line, e.column, "parse"))
        }
    }
    return Result.error(problem: stage1_driver_error("unreachable", 0, 0))
}

function stage1_driver_pipeline_error(err: Stage1PipelineError) -> Stage1DriverError {
    return stage1_driver_error(stage1_pipeline.error_text(err), 0, 0)
}

// Apply a canonical pipeline to an already-lowered XIR program.  HIR
// pipelines need the AST frontend and are handled by
// `stage1_driver_pipeline_compile_ast`.
function stage1_driver_pipeline_apply(xir: Stage1XirProgram, canonical: string, profile: string) -> Result<Stage1DriverPipelineResult, Stage1DriverError> {
    let input_count = stage1_driver_count_instructions(xir)
    let mutable effective = canonical
    if profile == "debug" then {
        effective = "debug"
    } else if profile == "release" then {
        if canonical == "legacy" or canonical == "debug" then {
            effective = "release"
        }
    } else if profile != "" then {
        return Result.error(problem: stage1_driver_error(
            "unknown profile `" + profile + "` (expected debug or release)", 0, 0))
    }
    if effective == "legacy" or effective == "debug" then {
        return Result.ok(value: Stage1DriverPipelineResult(
            xir: xir,
            pipeline_name: effective,
            profile: "debug",
            passes: [],
            optimized: false,
            notes: [],
            input_instructions: input_count,
            output_instructions: input_count))
    }
    if effective == "release" or effective == "opt" then {
        let mutable out = xir
        try {
            let mutable no_passes: [string] = []
            out = stage1_pipeline.optimize_program_selected_parallel(xir, "release", no_passes)
        } catch err: Stage1OptError {
            return Result.error(problem: stage1_driver_error(
                "XIR optimize: " + err.message, 0, 0))
        }
        return Result.ok(value: Stage1DriverPipelineResult(
            xir: out,
            pipeline_name: effective,
            profile: "release",
            passes: stage1_opt.pass_names(),
            optimized: true,
            notes: [],
            input_instructions: input_count,
            output_instructions: stage1_driver_count_instructions(out)))
    }
    if strings.starts_with(effective, "passes:") then {
        let passes = stage1_driver_pipeline_pass_list(effective)
        let mutable out = xir
        try {
            out = stage1_pipeline.optimize_program_selected_parallel(xir, "release", passes)
        } catch err: Stage1OptError {
            return Result.error(problem: stage1_driver_error(
                "XIR optimize: " + err.message, 0, 0))
        }
        return Result.ok(value: Stage1DriverPipelineResult(
            xir: out,
            pipeline_name: effective,
            profile: "release",
            passes: passes,
            optimized: true,
            notes: [],
            input_instructions: input_count,
            output_instructions: stage1_driver_count_instructions(out)))
    }
    if effective == "mir" then {
        when stage1_pipeline.xir_roundtrip(xir, false) is {
            Result.ok(value: out) => {
                let mutable passes: [string] = ["xir->mir", "mir->lir", "lir->xir"]
                return Result.ok(value: Stage1DriverPipelineResult(
                    xir: out,
                    pipeline_name: "mir",
                    profile: "debug",
                    passes: passes,
                    optimized: false,
                    notes: [],
                    input_instructions: input_count,
                    output_instructions: stage1_driver_count_instructions(out)))
            }
            Result.error(problem: e) => {
                return Result.error(problem: stage1_driver_pipeline_error(e))
            }
        }
    }
    if effective == "mir-opt" then {
        when stage1_pipeline.xir_roundtrip_mir(xir, true) is {
            Result.ok(value: out) => {
                let mutable passes: [string] = ["xir->mir", "mir_opt", "mir->lir", "lir->xir"]
                return Result.ok(value: Stage1DriverPipelineResult(
                    xir: out,
                    pipeline_name: "mir-opt",
                    profile: "release",
                    passes: passes,
                    optimized: true,
                    notes: [],
                    input_instructions: input_count,
                    output_instructions: stage1_driver_count_instructions(out)))
            }
            Result.error(problem: e) => {
                return Result.error(problem: stage1_driver_pipeline_error(e))
            }
        }
    }
    if effective == "ssa" then {
        when stage1_pipeline.xir_roundtrip(xir, true) is {
            Result.ok(value: out) => {
                let mutable passes: [string] = ["xir->mir", "mir->ssa", "ssa_opt", "ssa->mir", "mir->lir", "lir->xir"]
                return Result.ok(value: Stage1DriverPipelineResult(
                    xir: out,
                    pipeline_name: "ssa",
                    profile: "release",
                    passes: passes,
                    optimized: true,
                    notes: [],
                    input_instructions: input_count,
                    output_instructions: stage1_driver_count_instructions(out)))
            }
            Result.error(problem: e) => {
                return Result.error(problem: stage1_driver_pipeline_error(e))
            }
        }
    }
    if effective == "hir" or effective == "hir-release" then {
        return Result.error(problem: stage1_driver_error(
            "pipeline `" + effective + "` requires the AST frontend (use stage1_driver_pipeline_compile)", 0, 0))
    }
    return Result.error(problem: stage1_driver_error(
        "unknown pipeline `" + canonical + "`", 0, 0))
}

// Full frontend + middle-end pipeline from a loaded AST program.
function stage1_driver_pipeline_compile_ast(program: Stage1AstProgram, pipeline: string, profile: string) -> Result<Stage1DriverPipelineResult, Stage1DriverError> {
    let mutable canonical = "legacy"
    when stage1_driver_pipeline_resolve(pipeline) is {
        Result.ok(value: c) => { canonical = c }
        Result.error(problem: message) => {
            return Result.error(problem: stage1_driver_error(message, 0, 0))
        }
    }
    if profile != "" and profile != "debug" and profile != "release" then {
        return Result.error(problem: stage1_driver_error(
            "unknown profile `" + profile + "` (expected debug or release)", 0, 0))
    }
    if canonical == "hir" or canonical == "hir-release" then {
        // Baseline instruction count comes from the legacy lowering of the
        // same AST so facts/diff-opt can report before/after sizes.
        let mutable baseline_count = 0
        when stage1_lower.lower_program_result(program) is {
            Result.ok(value: baseline_xir) => {
                baseline_count = stage1_driver_count_instructions(baseline_xir)
            }
            Result.error(problem: _) => { }
        }
        let mutable hir = Stage1HirProgram(
            hh_module_name: Option.none, hh_imports: [], hh_module_imports: [],
            hh_constant_modules: [], hh_decl_exports: [], hh_module_exports: [],
            hh_module_symbols: [], hh_globals: [], hh_functions: [],
            hh_records: [], hh_choices: [], hh_interfaces: [], hh_aliases: [],
            hh_newtypes: [], hh_global_asm: [])
        when stage1_hir.from_ast(program) is {
            Result.ok(value: built) => { hir = built }
            Result.error(problem: e) => {
                return Result.error(problem: stage1_driver_error_phase(
                    "HIR: " + stage1_hir.error_text(e),
                    e.line, e.column, "lower"))
            }
        }
        let optimize = canonical == "hir-release"
        when stage1_pipeline.hir_roundtrip(hir, optimize) is {
            Result.ok(value: out) => {
                let mutable passes: [string] = ["ast->hir", "hir->mir"]
                if optimize then {
                    passes.push("mir->ssa")
                    passes.push("ssa_opt")
                    passes.push("ssa->mir")
                }
                passes.push("mir->lir")
                passes.push("lir->xir")
                let mutable notes: [string] = []
                if optimize then {
                    notes.push("release optimization uses the SSA layer when eligible, else stage1_mir_opt")
                }
                return Result.ok(value: Stage1DriverPipelineResult(
                    xir: out,
                    pipeline_name: canonical,
                    profile: "release",
                    passes: passes,
                    optimized: optimize,
                    notes: notes,
                    input_instructions: baseline_count,
                    output_instructions: stage1_driver_count_instructions(out)))
            }
            Result.error(problem: e) => {
                return Result.error(problem: stage1_driver_pipeline_error(e))
            }
        }
    }
    let mutable xir = Stage1XirProgram(
        functions: [], globals: [], global_kinds: [], init_slots: 0,
        init_body: [], records: [], choices: [], global_asm: [], main_name: "main")
    when stage1_lower.lower_program_result(program) is {
        Result.ok(value: lowered) => { xir = lowered }
        Result.error(problem: e) => {
            return Result.error(problem: stage1_driver_error_phase(
                e.message, e.line, e.column, "lower"))
        }
    }
    return stage1_driver_pipeline_apply(xir, canonical, profile)
}

// Full frontend + middle-end pipeline from source text.
function stage1_driver_pipeline_compile(source: string, extra_dirs: [string], pipeline: string, profile: string) -> Result<Stage1DriverPipelineResult, Stage1DriverError> {
    when stage1_driver_load_program(source, extra_dirs) is {
        Result.ok(value: program) => {
            return stage1_driver_pipeline_compile_ast(program, pipeline, profile)
        }
        Result.error(problem: e) => {
            return Result.error(problem: e)
        }
    }
    return Result.error(problem: stage1_driver_error("unreachable", 0, 0))
}

function stage1_driver_lower_source_with_pipeline(source: string, extra_dirs: [string], pipeline: string, profile: string) -> Result<Stage1XirProgram, Stage1DriverError> {
    when stage1_driver_pipeline_compile(source, extra_dirs, pipeline, profile) is {
        Result.ok(value: result) => {
            return Result.ok(value: result.xir)
        }
        Result.error(problem: e) => {
            return Result.error(problem: e)
        }
    }
    return Result.error(problem: stage1_driver_error("unreachable", 0, 0))
}

function stage1_driver_compile_source_with_pipeline(source: string, extra_dirs: [string], pipeline: string, profile: string) -> Result<string, Stage1DriverError> {
    when stage1_driver_pipeline_compile(source, extra_dirs, pipeline, profile) is {
        Result.ok(value: result) => {
            return stage1_driver_codegen(result.xir)
        }
        Result.error(problem: e) => {
            return Result.error(problem: e)
        }
    }
    return Result.error(problem: stage1_driver_error("unreachable", 0, 0))
}

// ---------------------------------------------------------------- facts JSON

function stage1_driver_func_features(f: Stage1XirFunc) -> [string] {
    let mutable has_calls = false
    let mutable has_builtins = false
    let mutable has_closures = false
    let mutable has_strings = false
    let mutable has_allocations = false
    let mutable has_globals = false
    let mutable has_asm = false
    let mutable has_throws = false
    let mutable has_control_flow = false
    let mutable has_arith = false
    let mutable has_float = false
    let mutable i = 0
    while i < f.xslot_kinds.length() {
        when f.xslot_kinds[i] is {
            Stage1XirScalarKind.sk_float => { has_float = true }
            _ => { }
        }
        i += 1
    }
    when f.xret_kind is {
        Stage1XirScalarKind.sk_float => { has_float = true }
        _ => { }
    }
    let mutable labels: {integer: integer} = {}
    i = 0
    while i < f.xbody.length() {
        when f.xbody[i] is {
            Stage1XirInstr.i_label(label: l) => { maps.set(labels, l, i) }
            _ => { }
        }
        i += 1
    }
    let mutable has_loops = false
    i = 0
    while i < f.xbody.length() {
        let instr = f.xbody[i]
        when instr is {
            Stage1XirInstr.i_call(payload: _p) => { has_calls = true }
            Stage1XirInstr.i_call_closure(payload: _p) => { has_calls = true; has_closures = true }
            Stage1XirInstr.i_method_call(payload: _p) => { has_calls = true }
            Stage1XirInstr.i_builtin(payload: _p) => { has_builtins = true }
            Stage1XirInstr.i_make_closure(payload: _p) => { has_closures = true }
            Stage1XirInstr.i_box_new(payload: _p) => { has_closures = true; has_allocations = true }
            Stage1XirInstr.i_box_get(payload: _p) => { has_closures = true }
            Stage1XirInstr.i_box_set(payload: _p) => { has_closures = true }
            Stage1XirInstr.i_const_string(payload: _p) => { has_strings = true; has_allocations = true }
            Stage1XirInstr.i_concat_string(payload: _p) => { has_strings = true; has_allocations = true }
            Stage1XirInstr.i_to_string_value(payload: _p) => { has_strings = true }
            Stage1XirInstr.i_make_list(payload: _p) => { has_allocations = true }
            Stage1XirInstr.i_make_map(payload: _p) => { has_allocations = true }
            Stage1XirInstr.i_make_tuple(payload: _p) => { has_allocations = true }
            Stage1XirInstr.i_record_new(payload: _p) => { has_allocations = true }
            Stage1XirInstr.i_choice_new(payload: _p) => { has_allocations = true }
            Stage1XirInstr.i_make_range(payload: _p) => { has_allocations = true }
            Stage1XirInstr.i_slice_get(payload: _p) => { has_allocations = true }
            Stage1XirInstr.i_iter_new(payload: _p) => { has_allocations = true }
            Stage1XirInstr.i_channel_new(dst: _d) => { has_allocations = true }
            Stage1XirInstr.i_get_global(payload: _p) => { has_globals = true }
            Stage1XirInstr.i_set_global(payload: _p) => { has_globals = true }
            Stage1XirInstr.i_inline_asm(payload: _p) => { has_asm = true }
            Stage1XirInstr.i_throw(src: _s) => { has_throws = true }
            Stage1XirInstr.i_set_throw(src: _s) => { has_throws = true }
            Stage1XirInstr.i_rethrow => { has_throws = true }
            Stage1XirInstr.i_fail(message: _m) => { has_throws = true }
            Stage1XirInstr.i_jump_if_throw(label: _l) => { has_throws = true }
            Stage1XirInstr.i_unary(payload: _p) => { has_arith = true }
            Stage1XirInstr.i_binary(payload: _p) => { has_arith = true }
            Stage1XirInstr.i_jump(label: l) => {
                has_control_flow = true
                when maps.get(labels, l) is {
                    Option.some(value: target) => { if target <= i then { has_loops = true } }
                    Option.none => { }
                }
            }
            Stage1XirInstr.i_jump_if_false(payload: p) => {
                has_control_flow = true
                when maps.get(labels, p.label) is {
                    Option.some(value: target) => { if target <= i then { has_loops = true } }
                    Option.none => { }
                }
            }
            Stage1XirInstr.i_jump_if_true(payload: p) => {
                has_control_flow = true
                when maps.get(labels, p.label) is {
                    Option.some(value: target) => { if target <= i then { has_loops = true } }
                    Option.none => { }
                }
            }
            Stage1XirInstr.i_return(value: _v) => { has_control_flow = true }
            _ => { }
        }
        i += 1
    }
    let mutable out: [string] = []
    if has_calls then { out.push("has_calls") }
    if has_builtins then { out.push("has_builtins") }
    if has_closures then { out.push("has_closures") }
    if has_strings then { out.push("has_strings") }
    if has_allocations then { out.push("has_allocations") }
    if has_globals then { out.push("has_globals") }
    if has_asm then { out.push("has_asm") }
    if has_throws then { out.push("has_throws") }
    if has_control_flow then { out.push("has_control_flow") }
    if has_loops then { out.push("has_loops") }
    if has_arith then { out.push("has_arith") }
    if has_float then { out.push("has_float") }
    return out
}

function stage1_driver_json_string_list(items: [string]) -> string {
    let mutable out = new_string_builder()
    out.append("[")
    let mutable i = 0
    while i < items.length() {
        if i > 0 then {
            out.append(", ")
        }
        out.append("\"")
        out.append(stage1_driver_json_escape(items[i]))
        out.append("\"")
        i += 1
    }
    out.append("]")
    return out.to_string()
}

function stage1_driver_find_xir_func(xir: Stage1XirProgram, name: string) -> Option<Stage1XirFunc> {
    let mutable i = 0
    while i < xir.functions.length() {
        if xir.functions[i].xname == name then {
            return Option.some(value: xir.functions[i])
        }
        i += 1
    }
    return Option.none
}

function stage1_driver_facts_json_with_jobs(source: string, source_label: string, extra_dirs: [string], pipeline: string, profile: string, jobs: integer) -> Result<string, Stage1DriverError> {
    let mutable program = Stage1AstProgram(
        module_name: Option.none, declarations: [], module_imports: [],
        constant_modules: [], decl_exports: [], module_exports: [],
        module_symbols: [])
    when stage1_driver_load_program(source, extra_dirs) is {
        Result.ok(value: loaded) => { program = loaded }
        Result.error(problem: e) => { return Result.error(problem: e) }
    }
    let mutable input_xir = Stage1XirProgram(
        functions: [], globals: [], global_kinds: [], init_slots: 0,
        init_body: [], records: [], choices: [], global_asm: [], main_name: "main")
    when stage1_lower.lower_program_result(program) is {
        Result.ok(value: lowered) => { input_xir = lowered }
        Result.error(problem: e) => {
            return Result.error(problem: stage1_driver_error_phase(
                e.message, e.line, e.column, "lower"))
        }
    }
    let mutable result = Stage1DriverPipelineResult(
        xir: input_xir, pipeline_name: "legacy", profile: "debug", passes: [],
        optimized: false, notes: [], input_instructions: 0, output_instructions: 0)
    when stage1_driver_pipeline_compile_ast(program, pipeline, profile) is {
        Result.ok(value: r) => { result = r }
        Result.error(problem: e) => { return Result.error(problem: e) }
    }
    return Result.ok(value: stage1_pipeline.facts_json_auto_with_jobs(
        source_label, "0.1.0", "stage1", result.pipeline_name, result.passes,
        input_xir, result.xir, jobs))
}

function stage1_driver_facts_json(source: string, source_label: string, extra_dirs: [string], pipeline: string, profile: string) -> Result<string, Stage1DriverError> {
    return stage1_driver_facts_json_with_jobs(source, source_label, extra_dirs, pipeline, profile, 0)
}

function stage1_driver_bool_text(value: boolean) -> string {
    if value then {
        return "true"
    }
    return "false"
}

// ---------------------------------------------------------------- content-addressed cache

constant STAGE1_DRIVER_CACHE_BUILD_ID = "stage1-0.1.0"
constant STAGE1_DRIVER_GC_NAMES: [string] = ["lxr", "zgc", "greentea", "datas"]

// Context recovered from the real compiler CLI arguments for the legacy
// `stage1_driver_cache_compile` entry point (kept for `stage1_main.x` /
// `stage1_cli_hooks.x` callers that do not yet pass backend options).  Direct
// library callers without a `build`/`run` command in the process arguments get
// the legacy C23 backend with the Stage 1 default GC.
record Stage1DriverCacheCliContext {
    cli: boolean,
    command: string,
    backend_tag: string,
    release: boolean,
    gc_kind: string,
    force_rebuild: boolean,
    jobs: integer,
}

function stage1_driver_gc_name_valid(raw: string) -> string {
    let lower = strings.to_ascii_lower(strings.trim(raw))
    if lower == "green-tea" or lower == "green_tea" then {
        return "greentea"
    }
    let mutable i = 0
    while i < STAGE1_DRIVER_GC_NAMES.length() {
        if STAGE1_DRIVER_GC_NAMES[i] == lower then {
            return lower
        }
        i += 1
    }
    return ""
}

function stage1_driver_backend_alias(raw: string) -> string {
    let lower = strings.to_ascii_lower(strings.trim(raw))
    if lower == "native" or lower == "x86-64" or lower == "x86_64" then {
        return "native"
    }
    if lower == "llvm" or lower == "llvm-ir" or lower == "llvm_ir" then {
        return "llvm"
    }
    if lower == "c" or lower == "legacy-c" or lower == "legacy_c" then {
        return "legacy-c"
    }
    if lower == "jit" then {
        return "jit"
    }
    if lower == "interp" or lower == "interpreter" then {
        return "interp"
    }
    return ""
}

function stage1_driver_cache_cli_context() -> Stage1DriverCacheCliContext {
    let args = os.arguments()
    let mutable command = ""
    if args.length() > 0 and not strings.starts_with(args[0], "-") then {
        command = args[0]
    }
    let mutable explicit_backend = ""
    let mutable release = false
    let mutable emit_only = false
    let mutable gc_kind = ""
    let mutable force_rebuild = false
    let mutable jobs = 0
    let mutable i = 0
    let mutable stop = false
    while i < args.length() and not stop {
        let token = args[i]
        if token == "--" then {
            stop = true
        } else if token == "--native" then {
            explicit_backend = "native"
            i += 1
        } else if token == "--legacy-c" then {
            explicit_backend = "legacy-c"
            i += 1
        } else if token == "--jit" then {
            explicit_backend = "jit"
            i += 1
        } else if token == "--interp" then {
            explicit_backend = "interp"
            i += 1
        } else if token == "--emit-llvm" then {
            explicit_backend = "llvm"
            if i + 1 < args.length() then {
                i += 2
            } else {
                i += 1
            }
        } else if strings.starts_with(token, "--emit-llvm=") then {
            explicit_backend = "llvm"
            i += 1
        } else if token == "--backend" then {
            if i + 1 < args.length() then {
                let b = stage1_driver_backend_alias(args[i + 1])
                if b != "" then {
                    explicit_backend = b
                }
                i += 2
            } else {
                i += 1
            }
        } else if strings.starts_with(token, "--backend=") then {
            when strings.cut_prefix(token, "--backend=") is {
                Option.some(value: value) => {
                    let b = stage1_driver_backend_alias(value)
                    if b != "" then {
                        explicit_backend = b
                    }
                }
                Option.none => { }
            }
            i += 1
        } else if token == "--emit" then {
            if i + 1 < args.length() then {
                if args[i + 1] == "c" or args[i + 1] == "xir" then {
                    emit_only = true
                }
                i += 2
            } else {
                i += 1
            }
        } else if strings.starts_with(token, "--emit=") then {
            when strings.cut_prefix(token, "--emit=") is {
                Option.some(value: value) => {
                    if value == "c" or value == "xir" then {
                        emit_only = true
                    }
                }
                Option.none => { }
            }
            i += 1
        } else if token == "--emit-c" or token == "--emit-xir" then {
            emit_only = true
            i += 1
        } else if token == "--release" then {
            release = true
            i += 1
        } else if token == "--gc" then {
            if i + 1 < args.length() then {
                let g = stage1_driver_gc_name_valid(args[i + 1])
                if g != "" then {
                    gc_kind = g
                }
                i += 2
            } else {
                i += 1
            }
        } else if strings.starts_with(token, "--gc=") then {
            when strings.cut_prefix(token, "--gc=") is {
                Option.some(value: value) => {
                    let g = stage1_driver_gc_name_valid(value)
                    if g != "" then {
                        gc_kind = g
                    }
                }
                Option.none => { }
            }
            i += 1
        } else if token == "-a" then {
            force_rebuild = true
            i += 1
        } else if token == "-j" or token == "--jobs" then {
            if i + 1 < args.length() then {
                when stage1_driver_parse_positive_int(args[i + 1]) is {
                    Option.some(value: n) => { jobs = n }
                    Option.none => { }
                }
                i += 2
            } else {
                i += 1
            }
        } else if strings.starts_with(token, "--jobs=") then {
            when strings.cut_prefix(token, "--jobs=") is {
                Option.some(value: value) => {
                    when stage1_driver_parse_positive_int(value) is {
                        Option.some(value: n) => { jobs = n }
                        Option.none => { }
                    }
                }
                Option.none => { }
            }
            i += 1
        } else {
            i += 1
        }
    }
    when os.environment(STAGE1_DRIVER_FORCE_REBUILD_ENV) is {
        Option.some(value: raw) => {
            if strings.trim(raw) == "1" then {
                force_rebuild = true
            }
        }
        Option.none => { }
    }
    when os.environment(STAGE1_DRIVER_JOBS_OVERRIDE_ENV) is {
        Option.some(value: raw) => {
            when stage1_driver_parse_positive_int(raw) is {
                Option.some(value: n) => { jobs = n }
                Option.none => { }
            }
        }
        Option.none => { }
    }
    if gc_kind == "" then {
        when os.environment("X_GC") is {
            Option.some(value: raw) => {
                let g = stage1_driver_gc_name_valid(raw)
                if g != "" then {
                    gc_kind = g
                }
            }
            Option.none => { }
        }
    }
    if gc_kind == "" then {
        gc_kind = "lxr"
    }
    let mutable from_cli = false
    let mutable backend_tag = "legacy-c"
    if command == "build" or command == "run" then {
        from_cli = true
        if explicit_backend != "" then {
            backend_tag = explicit_backend
        } else if emit_only then {
            backend_tag = "legacy-c"
        } else if release then {
            backend_tag = "llvm"
        } else {
            backend_tag = "native"
        }
    } else if explicit_backend != "" then {
        backend_tag = explicit_backend
    }
    return Stage1DriverCacheCliContext(
        cli: from_cli,
        command: command,
        backend_tag: backend_tag,
        release: release,
        gc_kind: gc_kind,
        force_rebuild: force_rebuild,
        jobs: jobs)
}

record Stage1DriverBackendArtifact {
    ba_bytes: Bytes,
    ba_text: string,
    ba_is_text: boolean,
}

// Produces the artifact bytes for `backend_tag` from source:
//   "legacy-c" C23 translation unit text
//   "xir"      dumped XIR text
//   "llvm"     LLVM IR text (is_release / gc_kind threaded through)
//   "native"   raw host executable image bytes (PE on Windows, ELF on Linux)
function stage1_driver_cache_produce_artifact(
    source: string,
    extra_dirs: [string],
    pipeline: string,
    profile: string,
    backend_tag: string,
    is_release: boolean,
    gc_kind: string) -> Result<Stage1DriverBackendArtifact, Stage1DriverError> {
    if backend_tag == "legacy-c" then {
        when stage1_driver_compile_source_with_pipeline(source, extra_dirs, pipeline, profile) is {
            Result.ok(value: c_text) => {
                return Result.ok(value: Stage1DriverBackendArtifact(
                    ba_bytes: bytes.from_string(c_text),
                    ba_text: c_text,
                    ba_is_text: true))
            }
            Result.error(problem: e) => { return Result.error(problem: e) }
        }
    }
    let mutable program_xir = Stage1XirProgram(
        functions: [], globals: [], global_kinds: [], init_slots: 0,
        init_body: [], records: [], choices: [], global_asm: [], main_name: "main")
    when stage1_driver_pipeline_compile(source, extra_dirs, pipeline, profile) is {
        Result.ok(value: result) => { program_xir = result.xir }
        Result.error(problem: e) => { return Result.error(problem: e) }
    }
    if backend_tag == "xir" then {
        let text = stage1_xir.dump_program(program_xir)
        return Result.ok(value: Stage1DriverBackendArtifact(
            ba_bytes: bytes.from_string(text),
            ba_text: text,
            ba_is_text: true))
    }
    if backend_tag == "llvm" then {
        when stage1_backend_api.compile_xir_to_llvm(program_xir, is_release, gc_kind) is {
            Result.ok(value: ir_text) => {
                return Result.ok(value: Stage1DriverBackendArtifact(
                    ba_bytes: bytes.from_string(ir_text),
                    ba_text: ir_text,
                    ba_is_text: true))
            }
            Result.error(problem: message) => {
                return Result.error(problem: stage1_driver_error("LLVM backend: " + message, 0, 0))
            }
        }
    }
    if backend_tag == "native" then {
        when stage1_backend_api.compile_xir_to_native(program_xir, is_release, gc_kind) is {
            Result.ok(value: image) => {
                return Result.ok(value: Stage1DriverBackendArtifact(
                    ba_bytes: image,
                    ba_text: "",
                    ba_is_text: false))
            }
            Result.error(problem: message) => {
                return Result.error(problem: stage1_driver_error("native backend: " + message, 0, 0))
            }
        }
    }
    return Result.error(problem: stage1_driver_error(
        "unknown cache backend tag `" + backend_tag + "` (expected native, llvm, xir, or legacy-c)", 0, 0))
}

// Canonical backend cache key: source SHA-256, canonical pipeline, profile,
// target, backend tag, release flag, GC kind and flags.
function stage1_driver_cache_backend_key(
    source: string,
    pipeline: string,
    profile: string,
    backend_tag: string,
    is_release: boolean,
    gc_kind: string) -> Result<string, Stage1DriverError> {
    let mutable canonical = "legacy"
    when stage1_driver_pipeline_resolve(pipeline) is {
        Result.ok(value: c) => { canonical = c }
        Result.error(problem: message) => {
            return Result.error(problem: stage1_driver_error(message, 0, 0))
        }
    }
    let mutable eff_profile = profile
    if eff_profile == "" then {
        eff_profile = "default"
    }
    let source_hash = stage1_cache.hash_string(source)
    let target = stage1_driver_host_triple()
    let mutable flags: [string] = ["pipeline=" + canonical, "profile=" + eff_profile]
    when stage1_cache.compute_backend_key(
        STAGE1_DRIVER_CACHE_BUILD_ID, source_hash, canonical, eff_profile, target,
        backend_tag, is_release, gc_kind, flags) is {
        Result.ok(value: key) => { return Result.ok(value: key) }
        Result.error(problem: e) => {
            return Result.error(problem: stage1_driver_error("cache: " + e.message, 0, 0))
        }
    }
    return Result.error(problem: stage1_driver_error("cache: unreachable", 0, 0))
}

// Backend-aware cache compile: looks up the artifact for `backend_tag`
// (unless `force_rebuild`), and on a miss produces either the C23 text
// ("legacy-c"), the XIR dump ("xir"), the LLVM IR text ("llvm") or the native
// executable image bytes ("native") and stores it under the backend key.
// Native/LLVM artifacts are never stored as C23 text.  `force_rebuild` (`-a`)
// skips the lookup (status "miss (forced)") and overwrites the entry.
function stage1_driver_cache_compile_backend(
    source: string,
    extra_dirs: [string],
    pipeline: string,
    profile: string,
    cache_root: string,
    cache_kind: string,
    use_cache: boolean,
    backend_tag_raw: string,
    is_release: boolean,
    gc_kind_raw: string,
    force_rebuild: boolean) -> Result<Stage1DriverCacheBackendResult, Stage1DriverError> {
    let mutable backend_tag = "legacy-c"
    when stage1_cache.normalize_backend_tag(backend_tag_raw) is {
        Option.some(value: tag) => { backend_tag = tag }
        Option.none => {
            return Result.error(problem: stage1_driver_error(
                "unknown cache backend tag `" + backend_tag_raw
                    + "` (expected native, llvm, xir, or legacy-c)", 0, 0))
        }
    }
    let mutable gc_kind = gc_kind_raw
    if gc_kind == "" then {
        gc_kind = "lxr"
    }
    if not use_cache then {
        when stage1_driver_cache_produce_artifact(source, extra_dirs, pipeline, profile, backend_tag, is_release, gc_kind) is {
            Result.ok(value: art) => {
                return Result.ok(value: Stage1DriverCacheBackendResult(
                    artifact: art.ba_bytes,
                    artifact_text: art.ba_text,
                    is_text: art.ba_is_text,
                    status: "disabled",
                    key: "",
                    message: "cache disabled",
                    backend_tag: backend_tag,
                    release: is_release,
                    gc_kind: gc_kind))
            }
            Result.error(problem: e) => { return Result.error(problem: e) }
        }
    }
    let mutable key = ""
    when stage1_driver_cache_backend_key(source, pipeline, profile, backend_tag, is_release, gc_kind) is {
        Result.ok(value: k) => { key = k }
        Result.error(problem: e) => { return Result.error(problem: e) }
    }
    let mutable lookup_status = "miss"
    let mutable lookup_message = ""
    let mutable have_hit = false
    let mutable hit_bytes = bytes.new()
    when stage1_cache.lookup_bytes(cache_root, cache_kind, key, force_rebuild) is {
        Result.ok(value: lookup) => {
            lookup_status = lookup.bl_status
            lookup_message = lookup.bl_message
            when lookup.bl_payload is {
                Option.some(value: data) => {
                    hit_bytes = data
                    have_hit = true
                }
                Option.none => { }
            }
        }
        Result.error(problem: e) => {
            lookup_status = "bypass"
            lookup_message = e.message
        }
    }
    let is_text_backend = backend_tag == "legacy-c" or backend_tag == "llvm" or backend_tag == "xir"
    if have_hit and not force_rebuild then {
        if is_text_backend then {
            when bytes.to_string(hit_bytes) is {
                Result.ok(value: hit_text) => {
                    return Result.ok(value: Stage1DriverCacheBackendResult(
                        artifact: hit_bytes,
                        artifact_text: hit_text,
                        is_text: true,
                        status: "hit",
                        key: key,
                        message: lookup_message,
                        backend_tag: backend_tag,
                        release: is_release,
                        gc_kind: gc_kind))
                }
                Result.error(problem: _) => {
                    lookup_status = "corrupt"
                }
            }
        } else {
            return Result.ok(value: Stage1DriverCacheBackendResult(
                artifact: hit_bytes,
                artifact_text: "",
                is_text: false,
                status: "hit",
                key: key,
                message: lookup_message,
                backend_tag: backend_tag,
                release: is_release,
                gc_kind: gc_kind))
        }
    }
    let mutable artifact = bytes.new()
    let mutable artifact_text = ""
    let mutable is_text = is_text_backend
    when stage1_driver_cache_produce_artifact(source, extra_dirs, pipeline, profile, backend_tag, is_release, gc_kind) is {
        Result.ok(value: art) => {
            artifact = art.ba_bytes
            artifact_text = art.ba_text
            is_text = art.ba_is_text
        }
        Result.error(problem: e) => { return Result.error(problem: e) }
    }
    let mutable final_status = "stored"
    let mutable final_message = lookup_message
    if force_rebuild then {
        final_status = "miss (forced)"
        final_message = "forced rebuild: cache lookup skipped and entry refreshed"
    } else if lookup_status == "corrupt" then {
        final_status = "stored-after-corrupt"
    }
    when stage1_cache.store_bytes(cache_root, cache_kind, key, artifact) is {
        Result.ok(value: _stored) => { }
        Result.error(problem: e) => {
            final_status = "store-failed"
            final_message = e.message
        }
    }
    return Result.ok(value: Stage1DriverCacheBackendResult(
        artifact: artifact,
        artifact_text: artifact_text,
        is_text: is_text,
        status: final_status,
        key: key,
        message: final_message,
        backend_tag: backend_tag,
        release: is_release,
        gc_kind: gc_kind))
}

// Legacy signature kept for existing callers (`stage1_main.x` and
// `stage1_cli_hooks.x`): recovers the CLI backend/release/GC/-a context from
// the process arguments and environment overrides, then runs the
// backend-aware cache.  Programmatic callers without a CLI `build`/`run`
// command keep the legacy C23 text cache semantics.
function stage1_driver_cache_compile(source: string, extra_dirs: [string], pipeline: string, profile: string, cache_root: string, cache_kind: string, use_cache: boolean) -> Result<Stage1DriverCacheCompileResult, Stage1DriverError> {
    let ctx = stage1_driver_cache_cli_context()
    let mutable backend_tag = ctx.backend_tag
    if backend_tag == "jit" or backend_tag == "interp" then {
        backend_tag = "legacy-c"
    }
    let mutable eff_release = ctx.release
    if profile == "release" then {
        eff_release = true
    }
    when stage1_driver_cache_compile_backend(
        source, extra_dirs, pipeline, profile, cache_root, cache_kind, use_cache,
        backend_tag, eff_release, ctx.gc_kind, ctx.force_rebuild) is {
        Result.ok(value: res) => {
            return Result.ok(value: Stage1DriverCacheCompileResult(
                c_text: res.artifact_text,
                status: res.status,
                key: res.key,
                message: res.message))
        }
        Result.error(problem: e) => { return Result.error(problem: e) }
    }
    return Result.error(problem: stage1_driver_error("cache: unreachable", 0, 0))
}

// ---------------------------------------------------------------- diff-opt

function stage1_driver_parse_diff_opt_args(args: [string]) -> Stage1DriverDiffOptArgs {
    let mutable input = ""
    let mutable has_input = false
    let mutable json = false
    let mutable cc = stage1_driver_env_cc()
    let mutable cflags = stage1_driver_env_raw("X_CFLAGS")
    let mutable includes: [string] = []
    let mutable pipeline = "release"
    let mutable prog_args: [string] = []
    let mutable help = false
    let mutable error = ""
    let mutable i = 0
    let mutable running = true
    while i < args.length() and error == "" and not help and running {
        let token = args[i]
        if token == "--" then {
            let mutable j = i + 1
            while j < args.length() {
                prog_args.push(args[j])
                j += 1
            }
            running = false
        } else if token == "--help" or token == "-h" then {
            help = true
        } else if token == "--json" then {
            json = true
            i += 1
        } else if token == "--cc" then {
            if i + 1 >= args.length() then {
                error = "option `--cc` requires a value"
            } else {
                cc = args[i + 1]
                i += 2
            }
        } else if token == "--cflags" then {
            if i + 1 >= args.length() then {
                error = "option `--cflags` requires a value"
            } else {
                cflags = args[i + 1]
                i += 2
            }
        } else if token == "--pipeline" then {
            if i + 1 >= args.length() then {
                error = "option `--pipeline` requires a value"
            } else {
                when stage1_driver_pipeline_resolve(args[i + 1]) is {
                    Result.ok(value: _c) => {
                        pipeline = args[i + 1]
                        i += 2
                    }
                    Result.error(problem: message) => { error = message }
                }
            }
        } else if strings.starts_with(token, "--pipeline=") then {
            when strings.cut_prefix(token, "--pipeline=") is {
                Option.some(value: value) => {
                    when stage1_driver_pipeline_resolve(value) is {
                        Result.ok(value: _c) => {
                            pipeline = value
                            i += 1
                        }
                        Result.error(problem: message) => { error = message }
                    }
                }
                Option.none => { error = "unknown option `" + token + "`" }
            }
        } else if token == "-I" then {
            if i + 1 >= args.length() then {
                error = "option `-I` requires a value"
            } else {
                let value = args[i + 1]
                let dir_error = stage1_driver_include_dir_error(value)
                if dir_error != "" then {
                    error = dir_error
                } else {
                    includes = stage1_driver_include_add(includes, value)
                    i += 2
                }
            }
        } else if token.length() > 2 and strings.starts_with(token, "-I") then {
            when strings.cut_prefix(token, "-I") is {
                Option.some(value: value) => {
                    let dir_error = stage1_driver_include_dir_error(value)
                    if dir_error != "" then {
                        error = dir_error
                    } else {
                        includes = stage1_driver_include_add(includes, value)
                        i += 1
                    }
                }
                Option.none => { error = "unknown option `" + token + "`" }
            }
        } else if stage1_driver_cli_is_option(token) then {
            error = "unknown option `" + token + "`"
        } else if not has_input then {
            input = token
            has_input = true
            i += 1
        } else {
            error = "unexpected argument `" + token + "`"
        }
    }
    return Stage1DriverDiffOptArgs(
        input: input, has_input: has_input, json: json, cc: cc, cflags: cflags,
        includes: includes, pipeline: pipeline, prog_args: prog_args,
        help: help, error: error)
}

function stage1_driver_run_capture(program: string, args: [string], cwd: string) -> Result<Stage1DriverRunCapture, string> {
    when process.run(program, args, bytes.new(), cwd) is {
        Result.ok(value: output) => {
            let mutable code = 1
            when output.status is {
                ProcessStatus.exited(code: c) => { code = c }
                ProcessStatus.signaled(signal: s) => { code = 128 + s }
            }
            let mutable out_text = ""
            when bytes.to_string(output.stdout) is {
                Result.ok(value: t) => { out_text = t }
                Result.error(problem: _) => { }
            }
            let mutable err_text = ""
            when bytes.to_string(output.stderr) is {
                Result.ok(value: t) => { err_text = t }
                Result.error(problem: _) => { }
            }
            return Result.ok(value: Stage1DriverRunCapture(
                exit_code: code, stdout: out_text, stderr: err_text))
        }
        Result.error(problem: e) => {
            return Result.error(problem: e.message)
        }
    }
    return Result.error(problem: "process run failed")
}

function stage1_driver_diff_opt_source(source: string, source_label: string, extra_dirs: [string], pipeline: string, cc: string, cflags: string, target: Option<string>, prog_args: [string]) -> Result<Stage1DriverDiffOptResult, Stage1DriverError> {
    let mutable canonical = "release"
    when stage1_driver_pipeline_resolve(pipeline) is {
        Result.ok(value: c) => { canonical = c }
        Result.error(problem: message) => {
            return Result.error(problem: stage1_driver_error(message, 0, 0))
        }
    }
    let mutable debug_c = ""
    when stage1_driver_compile_source_with_pipeline(source, extra_dirs, "debug", "debug") is {
        Result.ok(value: c) => { debug_c = c }
        Result.error(problem: e) => { return Result.error(problem: e) }
    }
    let mutable release_c = ""
    when stage1_driver_compile_source_with_pipeline(source, extra_dirs, canonical, "release") is {
        Result.ok(value: c) => { release_c = c }
        Result.error(problem: e) => { return Result.error(problem: e) }
    }
    let mutable temp_dir = ""
    when filesystem.temporary_directory() is {
        Result.ok(value: dir) => { temp_dir = dir }
        Result.error(problem: e) => {
            return Result.error(problem: stage1_driver_error(
                "cannot create temporary directory: " + e.message, 0, 0))
        }
    }
    let debug_c_file = path.join([temp_dir, "debug.c"])
    let release_c_file = path.join([temp_dir, "release.c"])
    let exe_suffix = ""
    let mutable debug_exe = path.join([temp_dir, "debug"])
    let mutable release_exe = path.join([temp_dir, "release"])
    if os.is_windows() then {
        debug_exe = path.join([temp_dir, "debug.exe"])
        release_exe = path.join([temp_dir, "release.exe"])
    }
    let mutable failed = false
    let mutable fail_message = ""
    let mutable fail_stage = ""
    when filesystem.write_text(debug_c_file, debug_c) is {
        Result.ok(value: _) => { }
        Result.error(problem: e) => {
            failed = true
            fail_stage = "io"
            fail_message = "cannot write debug C: " + e.message
        }
    }
    if not failed then {
        when filesystem.write_text(release_c_file, release_c) is {
            Result.ok(value: _) => { }
            Result.error(problem: e) => {
                failed = true
                fail_stage = "io"
                fail_message = "cannot write release C: " + e.message
            }
        }
    }
    if not failed then {
        let debug_argv = stage1_driver_compile_argv(cc, cflags, "0", false, target, debug_c_file, debug_exe)
        when stage1_driver_run_capture(debug_argv.program, debug_argv.arguments, temp_dir) is {
            Result.ok(value: cap) => {
                if cap.exit_code != 0 then {
                    failed = true
                    fail_stage = "build"
                    fail_message = "debug (-O0) build failed with status " + string(cap.exit_code) + "\n" + cap.stdout + cap.stderr
                }
            }
            Result.error(problem: message) => {
                failed = true
                fail_stage = "build"
                fail_message = "debug (-O0) build failed: " + message
            }
        }
    }
    if not failed then {
        let release_argv = stage1_driver_compile_argv(cc, cflags, "3", false, target, release_c_file, release_exe)
        when stage1_driver_run_capture(release_argv.program, release_argv.arguments, temp_dir) is {
            Result.ok(value: cap) => {
                if cap.exit_code != 0 then {
                    failed = true
                    fail_stage = "build"
                    fail_message = "release (-O3) build failed with status " + string(cap.exit_code) + "\n" + cap.stdout + cap.stderr
                }
            }
            Result.error(problem: message) => {
                failed = true
                fail_stage = "build"
                fail_message = "release (-O3) build failed: " + message
            }
        }
    }
    let mutable result = Stage1DriverDiffOptResult(
        ok: false, file: source_label, stage: "", message: "",
        debug_exit: 0, release_exit: 0,
        debug_stdout: "", release_stdout: "", debug_stderr: "", release_stderr: "",
        match_exit: false, match_stdout: false, match_stderr: false,
        debug_pipeline: "debug", release_pipeline: canonical,
        debug_c_bytes: debug_c.length(), release_c_bytes: release_c.length())
    if failed then {
        result = Stage1DriverDiffOptResult(
            ok: false, file: source_label, stage: fail_stage, message: fail_message,
            debug_exit: 0, release_exit: 0,
            debug_stdout: "", release_stdout: "", debug_stderr: "", release_stderr: "",
            match_exit: false, match_stdout: false, match_stderr: false,
            debug_pipeline: "debug", release_pipeline: canonical,
            debug_c_bytes: debug_c.length(), release_c_bytes: release_c.length())
    } else {
        let debug_run_dir = path.join([temp_dir, "debug-run"])
        let release_run_dir = path.join([temp_dir, "release-run"])
        when filesystem.create_directory(debug_run_dir) is {
            Result.ok(value: _) => { }
            Result.error(problem: _) => { }
        }
        when filesystem.create_directory(release_run_dir) is {
            Result.ok(value: _) => { }
            Result.error(problem: _) => { }
        }
        let mutable debug_cap = Stage1DriverRunCapture(exit_code: 1, stdout: "", stderr: "")
        let mutable release_cap = Stage1DriverRunCapture(exit_code: 1, stdout: "", stderr: "")
        let mutable run_failed = false
        let mutable run_message = ""
        when stage1_driver_run_capture(debug_exe, prog_args, debug_run_dir) is {
            Result.ok(value: cap) => { debug_cap = cap }
            Result.error(problem: message) => {
                run_failed = true
                run_message = "debug run failed: " + message
            }
        }
        if not run_failed then {
            when stage1_driver_run_capture(release_exe, prog_args, release_run_dir) is {
                Result.ok(value: cap) => { release_cap = cap }
                Result.error(problem: message) => {
                    run_failed = true
                    run_message = "release run failed: " + message
                }
            }
        }
        if run_failed then {
            result = Stage1DriverDiffOptResult(
                ok: false, file: source_label, stage: "run", message: run_message,
                debug_exit: 0, release_exit: 0,
                debug_stdout: "", release_stdout: "", debug_stderr: "", release_stderr: "",
                match_exit: false, match_stdout: false, match_stderr: false,
                debug_pipeline: "debug", release_pipeline: canonical,
                debug_c_bytes: debug_c.length(), release_c_bytes: release_c.length())
        } else {
            let m_exit = debug_cap.exit_code == release_cap.exit_code
            let m_out = debug_cap.stdout == release_cap.stdout
            let m_err = debug_cap.stderr == release_cap.stderr
            result = Stage1DriverDiffOptResult(
                ok: m_exit and m_out and m_err,
                file: source_label,
                stage: "",
                message: "",
                debug_exit: debug_cap.exit_code,
                release_exit: release_cap.exit_code,
                debug_stdout: debug_cap.stdout,
                release_stdout: release_cap.stdout,
                debug_stderr: debug_cap.stderr,
                release_stderr: release_cap.stderr,
                match_exit: m_exit,
                match_stdout: m_out,
                match_stderr: m_err,
                debug_pipeline: "debug",
                release_pipeline: canonical,
                debug_c_bytes: debug_c.length(),
                release_c_bytes: release_c.length())
        }
    }
    when filesystem.remove_all(temp_dir) is {
        Result.ok(value: _) => { }
        Result.error(problem: _) => { }
    }
    return Result.ok(value: result)
}

function stage1_driver_diff_opt_render_human(result: Stage1DriverDiffOptResult) -> string {
    let mutable out = new_string_builder()
    if result.stage != "" then {
        out.append("x diff-opt: " + result.message + "\n")
        return out.to_string()
    }
    out.append("diff-opt " + result.file + ": ")
    if result.ok then {
        out.append("MATCH\n")
    } else {
        out.append("MISMATCH\n")
    }
    out.append("  exit_code: debug=" + string(result.debug_exit) + " release=" + string(result.release_exit) + " ")
    if result.match_exit then { out.append("ok\n") } else { out.append("DIFF\n") }
    out.append("  stdout: debug=" + string(result.debug_stdout.length()) + " bytes release=" + string(result.release_stdout.length()) + " bytes ")
    if result.match_stdout then { out.append("ok\n") } else { out.append("DIFF\n") }
    out.append("  stderr: debug=" + string(result.debug_stderr.length()) + " bytes release=" + string(result.release_stderr.length()) + " bytes ")
    if result.match_stderr then { out.append("ok\n") } else { out.append("DIFF\n") }
    return out.to_string()
}

function stage1_driver_diff_opt_render_json(result: Stage1DriverDiffOptResult) -> string {
    let mutable out = new_string_builder()
    out.append("{{\"ok\":" + stage1_driver_bool_text(result.ok))
    out.append(",\"file\":\"" + stage1_driver_json_escape(result.file) + "\"")
    if result.stage != "" then {
        out.append(",\"stage\":\"" + stage1_driver_json_escape(result.stage) + "\"")
        out.append(",\"message\":\"" + stage1_driver_json_escape(result.message) + "\"")
    }
    out.append(",\"debug\":{{\"exit_code\":" + string(result.debug_exit)
        + ",\"stdout\":\"" + stage1_driver_json_escape(result.debug_stdout)
        + "\",\"stderr\":\"" + stage1_driver_json_escape(result.debug_stderr) + "\"}}")
    out.append(",\"release\":{{\"exit_code\":" + string(result.release_exit)
        + ",\"stdout\":\"" + stage1_driver_json_escape(result.release_stdout)
        + "\",\"stderr\":\"" + stage1_driver_json_escape(result.release_stderr) + "\"}}")
    out.append(",\"matches\":{{\"exit_code\":" + stage1_driver_bool_text(result.match_exit)
        + ",\"stdout\":" + stage1_driver_bool_text(result.match_stdout)
        + ",\"stderr\":" + stage1_driver_bool_text(result.match_stderr) + "}}")
    out.append(",\"pipeline\":{{\"debug\":\"" + stage1_driver_json_escape(result.debug_pipeline)
        + "\",\"release\":\"" + stage1_driver_json_escape(result.release_pipeline) + "\"}}")
    out.append(",\"c_bytes\":{{\"debug\":" + string(result.debug_c_bytes)
        + ",\"release\":" + string(result.release_c_bytes) + "}}")
    out.append("}}\n")
    return out.to_string()
}

function stage1_driver_diff_opt_help() -> string {
    return "Usage:\n  x diff-opt <file.x> [options] [-- args...]\n\nCompile the program twice through the C23 backend, once with unoptimized\nXIR and C -O0 (debug) and once with release-optimized XIR and C -O3\n(release), then run both executables with the same arguments in isolated\ndirectories.  Exit code, raw stdout bytes and raw stderr bytes must match;\notherwise the differences are reported and the command exits 1.\n\nOptions:\n  --cc <command>          C compiler command (default: X_CC, else \"zig cc\"/cc)\n  --cflags <flags>        Extra C compiler flags (default: X_CFLAGS)\n  --pipeline <spec>       Release XIR pipeline (default: release)\n  -I <dir>                Add <dir> to the X module import search path\n  --json                  Print a machine-readable comparison object\n  -h, --help              Show this help\n\nEverything after `--` is passed to both compiled programs.  A frontend or\nbuild failure exits 1 (usage errors exit 2).\n"
}

function stage1_driver_diff_opt_run(args: [string]) -> Stage1DriverDiffOptOutput {
    let parsed = stage1_driver_parse_diff_opt_args(args)
    if parsed.error != "" then {
        return Stage1DriverDiffOptOutput(
            text: "x diff-opt: " + parsed.error + "\n" + stage1_driver_diff_opt_help(),
            exit_code: 2, ok: false, to_stderr: true)
    }
    if parsed.help then {
        return Stage1DriverDiffOptOutput(
            text: stage1_driver_diff_opt_help(), exit_code: 0, ok: true, to_stderr: false)
    }
    if not parsed.has_input then {
        return Stage1DriverDiffOptOutput(
            text: "x diff-opt: missing input file\n" + stage1_driver_diff_opt_help(),
            exit_code: 2, ok: false, to_stderr: true)
    }
    let mutable source = ""
    when filesystem.read_text(parsed.input) is {
        Result.ok(value: text) => { source = text }
        Result.error(problem: e) => {
            if parsed.json then {
                let failed = Stage1DriverDiffOptResult(
                    ok: false, file: parsed.input, stage: "io", message: e.message,
                    debug_exit: 0, release_exit: 0,
                    debug_stdout: "", release_stdout: "", debug_stderr: "", release_stderr: "",
                    match_exit: false, match_stdout: false, match_stderr: false,
                    debug_pipeline: "debug", release_pipeline: parsed.pipeline,
                    debug_c_bytes: 0, release_c_bytes: 0)
                return Stage1DriverDiffOptOutput(
                    text: stage1_driver_diff_opt_render_json(failed),
                    exit_code: 2, ok: false, to_stderr: false)
            }
            return Stage1DriverDiffOptOutput(
                text: "x: " + e.message + "\n", exit_code: 2, ok: false, to_stderr: true)
        }
    }
    when stage1_driver_diff_opt_source(source, parsed.input, parsed.includes, parsed.pipeline, parsed.cc, parsed.cflags, Option.none, parsed.prog_args) is {
        Result.ok(value: result) => {
            let mutable code = 1
            if result.ok then {
                code = 0
            }
            if parsed.json then {
                return Stage1DriverDiffOptOutput(
                    text: stage1_driver_diff_opt_render_json(result),
                    exit_code: code,
                    ok: result.ok,
                    to_stderr: false)
            }
            return Stage1DriverDiffOptOutput(
                text: stage1_driver_diff_opt_render_human(result),
                exit_code: code,
                ok: result.ok,
                to_stderr: false)
        }
        Result.error(problem: e) => {
            let formatted = stage1_driver_format_error(parsed.input, source, e)
            if parsed.json then {
                let failed = Stage1DriverDiffOptResult(
                    ok: false, file: parsed.input, stage: "frontend", message: e.message,
                    debug_exit: 0, release_exit: 0,
                    debug_stdout: "", release_stdout: "", debug_stderr: "", release_stderr: "",
                    match_exit: false, match_stdout: false, match_stderr: false,
                    debug_pipeline: "debug", release_pipeline: parsed.pipeline,
                    debug_c_bytes: 0, release_c_bytes: 0)
                return Stage1DriverDiffOptOutput(
                    text: stage1_driver_diff_opt_render_json(failed),
                    exit_code: 1, ok: false, to_stderr: false)
            }
            return Stage1DriverDiffOptOutput(
                text: formatted, exit_code: 1, ok: false, to_stderr: true)
        }
    }
    return Stage1DriverDiffOptOutput(
        text: "x diff-opt: unreachable\n", exit_code: 2, ok: false, to_stderr: true)
}

// ---------------------------------------------------------------- CLI helpers
//
// Pure-ish helpers shared by src/stage1_main.x and exercised by
// tests/driver_selftest.x: version text, JSON diagnostic rendering, resolved
// toolchain environment (`x env`) and command-line argument parsing.
// They mirror compiler/lib/xcli_*.ml and compiler/bin/x.ml.

function stage1_driver_version_short() -> string {
    return "0.1.0"
}

function stage1_driver_version_text() -> string {
    return "x 0.1.0 (stage1 X)"
}

// ---------------------------------------------------------------- JSON diagnostics

// ---- begin Xdiag rules ported from compiler/lib/xdiag.ml ----
// Generated table: 189 rules in registration order (first match wins).
constant STAGE1_DRIVER_XDIAG_CODES: [string] = [
    "XVET001", "XVET002", "XVET003", "XVET004", "XVET005", "XVET006", "XCLI001", "XCLI002", "XCLI003", "XCLI004",
    "XCLI005", "XCLI006", "XCLI007", "XBLD001", "XIO001", "XLEX001", "XLEX002", "XLEX003", "XLEX004", "XLEX005",
    "XLEX006", "XLEX007", "XLEX008", "XLEX009", "XLEX010", "XLEX011", "XLEX012", "XLEX013", "XLEX014", "XLEX015",
    "XLEX016", "XLEX017", "XLEX018", "XLEX021", "XLEX019", "XLEX020", "XLEX022", "XLEX023", "XLEX024", "XLEX025",
    "XLEX026", "XLEX027", "XLEX028", "XLEX029", "XLEX030", "XLEX031", "XLEX032", "XLEX033", "XLEX034", "XPRS001",
    "XPRS002", "XPRS003", "XPRS004", "XPRS005", "XPRS006", "XPRS007", "XPRS008", "XPRS009", "XPRS010", "XPRS011",
    "XPRS012", "XPRS013", "XPRS014", "XPRS015", "XPRS016", "XPRS017", "XPRS018", "XPRS019", "XPRS020", "XPRS021",
    "XPRS022", "XPRS023", "XPRS024", "XPRS025", "XPRS026", "XIFC001", "XIFC002", "XIFC003", "XIFC004", "XIFC005",
    "XIFC006", "XIFC008", "XIFC007", "XIFC009", "XIFC010", "XIFC011", "XIFC012", "XIFC013", "XIFC014", "XIFC015",
    "XIFC016", "XIFC017", "XIFC018", "XTYP001", "XMOD001", "XMOD002", "XMOD003", "XMOD004", "XMOD005", "XMOD006",
    "XMOD007", "XMOD008", "XMOD009", "XMOD010", "XMOD011", "XMOD012", "XMOD013", "XMOD014", "XMOD015", "XLOW001",
    "XLOW002", "XLOW003", "XLOW004", "XLOW005", "XLOW006", "XLOW007", "XLOW008", "XLOW009", "XLOW010", "XLOW011",
    "XLOW012", "XLOW013", "XLOW014", "XLOW015", "XLOW016", "XLOW017", "XLOW018", "XLOW019", "XLOW020", "XLOW021",
    "XLOW022", "XLOW023", "XLOW024", "XLOW025", "XLOW026", "XLOW027", "XLOW028", "XLOW029", "XLOW030", "XLOW031",
    "XLOW032", "XLOW033", "XLOW034", "XLOW035", "XLOW036", "XLOW037", "XLOW038", "XLOW039", "XLOW040", "XLOW041",
    "XLOW042", "XLOW043", "XLOW044", "XLOW045", "XLOW046", "XLOW047", "XLOW048", "XLOW049", "XLOW050", "XLOW051",
    "XLOW052", "XLOW053", "XLOW054", "XLOW055", "XLOW056", "XLOW057", "XLOW058", "XLOW059", "XLOW060", "XLOW061",
    "XLOW062", "XLOW063", "XLOW064", "XLOW065", "XLOW066", "XLOW067", "XLOW068", "XLOW069", "XLOW070", "XLOW071",
    "XLOW072", "XLOW073", "XLOW074", "XLOW075", "XLOW076", "XLOW077", "XLOW078", "XLOW079", "XINT001"
]

constant STAGE1_DRIVER_XDIAG_CATS: [string] = [
    "vet", "vet", "vet", "vet", "vet", "vet", "cli", "cli", "cli", "cli",
    "cli", "cli", "cli", "build", "io", "lex", "lex", "lex", "lex", "lex",
    "lex", "lex", "lex", "lex", "lex", "lex", "lex", "lex", "lex", "lex",
    "lex", "lex", "lex", "lex", "lex", "lex", "lex", "lex", "lex", "lex",
    "lex", "lex", "lex", "lex", "lex", "lex", "lex", "lex", "lex", "parse",
    "parse", "parse", "parse", "parse", "parse", "parse", "parse", "parse", "parse", "parse",
    "parse", "parse", "parse", "parse", "parse", "parse", "parse", "parse", "parse", "parse",
    "parse", "parse", "parse", "parse", "parse", "interface", "interface", "interface", "interface", "interface",
    "interface", "interface", "interface", "interface", "interface", "interface", "interface", "interface", "interface", "interface",
    "interface", "interface", "interface", "type", "module", "module", "module", "module", "module", "module",
    "module", "module", "module", "module", "module", "module", "module", "module", "module", "name",
    "mutability", "mutability", "mutability", "mutability", "type", "type", "type", "type", "call", "call",
    "name", "call", "call", "call", "call", "call", "name", "name", "type", "call",
    "type", "name", "name", "type", "call", "call", "type", "call", "mutability", "mutability",
    "call", "asm", "asm", "asm", "asm", "asm", "asm", "asm", "asm", "asm",
    "asm", "asm", "name", "call", "call", "call", "control", "control", "control", "pattern",
    "pattern", "pattern", "pattern", "call", "call", "mutability", "control", "control", "control", "name",
    "name", "name", "type", "name", "entry", "control", "control", "pattern", "name", "name",
    "name", "name", "name", "asm", "asm", "entry", "pattern", "pattern", "internal"
]

constant STAGE1_DRIVER_XDIAG_HELP: [string] = [
    "Add parentheses to make the intended grouping explicit.", "Add parentheses to make the intended grouping explicit.", "Add parentheses to make the intended grouping explicit.", "Add parentheses to make the intended grouping explicit.",
    "Compare one relation at a time and combine the results with `and`.", "Remove the unreachable statement or restructure the control flow.", "", "",
    "", "", "", "",
    "Pass a `.x` file path or a package pattern that matches at least one source file.", "Run `x build -n` or `x build -x` to inspect the C compiler command; the X frontend already succeeded.", "Check that the file path exists and is readable.", "Write the ASCII X keyword or operator instead of a mathematical symbol.",
    "", "", "", "",
    "", "", "Write exactly two hexadecimal digits after `\\x`, for example `\\x41`.", "",
    "", "", "Add the closing `\"` before the end of the literal.", "Close the string literal before the line break.",
    "", "Add `*/` to close the block comment.", "", "Add `'` to close the character literal.",
    "Add a closing backtick to end the raw string.", "", "", "",
    "", "Use `until` for an exclusive bound or `through` for an inclusive bound; slices are `from start until/through end`.", "Use `+=` or `-=` instead of `++`/`--`.", "Replace the old notation with the X spelling named in the message.",
    "Replace the old notation with the X spelling named in the message.", "Replace the old notation with the X spelling named in the message.", "Replace the old notation with the X spelling named in the message.", "Replace the old notation with the X spelling named in the message.",
    "Replace the old notation with the X spelling named in the message.", "Replace the old notation with the X spelling named in the message.", "Replace the old notation with the X spelling named in the message.", "",
    "Remove or replace the character; the message names the Unicode code point.", "Check the token at this position; the message names the expected token and the token that was found.", "", "",
    "", "", "", "",
    "", "", "Add the missing `}}` to close this construct.", "Add the missing `}}` to close this construct.",
    "Add the missing `}}` to close this construct.", "", "Add the missing `}}` to close this construct.", "Add the missing `}}` to close this construct.",
    "Add the missing `)` to close the variant field list.", "Add the missing `}}` to close this construct.", "", "",
    "", "", "", "",
    "Use `when value is {{ pattern -> ... }}` instead.", "Rewrite the declaration with the current X keyword named in the message.", "", "",
    "", "", "", "",
    "", "", "", "Add the missing method to the `<Interface>Impl` record or remove the interface implementation convention.",
    "", "", "", "",
    "", "", "", "",
    "Remove or rename the duplicate interface declaration.", "Convert the value explicitly with `as <type>`, or change the expected type.", "Export the symbol from its module or import the module that provides it.", "",
    "", "", "", "",
    "", "", "Check the import path and the `-I` module search directories.", "",
    "", "", "", "",
    "", "Choose a new name or wrap the declaration in an inner block.", "Declare the binding with `let mutable` or remove the assignment.", "Declare the binding with `let mutable` or remove the assignment.",
    "Constants cannot be reassigned; use a `let mutable` binding.", "Mark the method `mutable self` if it must modify `self`.", "", "",
    "", "", "", "Pass the number of arguments named in the message; named arguments use `name: value`.",
    "", "", "", "",
    "", "Pass every required parameter or give the parameter a default value.", "Declare the name before using it, or check its spelling and imports.", "",
    "", "", "", "",
    "Use one of the variants declared by this choice type.", "", "", "",
    "", "", "Declare the receiver with `let mutable` or make the method non-mutating.", "Mark the method `mutable self` if it must modify `self`.",
    "", "", "", "",
    "", "", "", "",
    "", "", "", "",
    "", "", "", "",
    "", "", "", "",
    "", "", "", "",
    "", "", "", "",
    "", "", "", "Move the referenced constant above this declaration.",
    "", "", "Define `function main() {{ ... }}` as the program entry point.", "",
    "", "", "", "",
    "", "", "", "",
    "", "`main` takes no parameters; read arguments with `argument_integer`.", "", "",
    "This is an internal compiler invariant failure; please report the input file."
]

constant STAGE1_DRIVER_XDIAG_MA: [integer] = [
    1, 1, 1, 1, 1, 2, 1, 1, 1, 1, 1, 2, 1, 1, 1, 1,
    1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1,
    1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1,
    1, 1, 1, 1, 1, 2, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1,
    1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1,
    1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1,
    1, 1, 1, 1, 1, 1, 2, 1, 1, 1, 1, 1, 1, 1, 2, 2,
    2, 1, 1, 1, 1, 1, 1, 1, 1, 1, 2, 1, 2, 2, 2, 1,
    1, 1, 1, 2, 2, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1,
    1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 2, 1, 1,
    1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 2, 2, 1, 2, 1, 1,
    1, 1, 1, 2, 2, 2, 2, 1, 1, 1, 1, 1, 2
]

constant STAGE1_DRIVER_XDIAG_MB: [integer] = [
    0, 0, 0, 0, 0, 0, 0, 1, 1, 0, 0, 3, 0, 0, 0, 0,
    0, 0, 0, 0, 0, 0, 0, 1, 0, 0, 0, 0, 0, 0, 0, 0,
    0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0,
    0, 1, 0, 0, 0, 1, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0,
    0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 1, 0, 0, 0, 0,
    0, 0, 1, 1, 1, 1, 0, 0, 0, 1, 1, 0, 0, 1, 0, 1,
    0, 0, 0, 0, 0, 1, 3, 0, 0, 1, 0, 0, 0, 0, 1, 1,
    0, 0, 0, 0, 0, 0, 0, 1, 0, 0, 0, 0, 1, 0, 0, 0,
    0, 0, 0, 0, 1, 0, 0, 0, 0, 0, 0, 0, 1, 0, 0, 0,
    0, 0, 1, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0,
    0, 0, 1, 0, 0, 0, 0, 0, 0, 0, 1, 1, 0, 3, 0, 0,
    0, 0, 0, 1, 1, 1, 1, 0, 0, 0, 0, 0, 0
]

constant STAGE1_DRIVER_XDIAG_MC: [integer] = [
    0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0,
    0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0,
    0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0,
    0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0,
    0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 1, 0, 0, 0, 0,
    0, 0, 0, 0, 0, 0, 0, 0, 0, 1, 0, 0, 0, 1, 0, 1,
    0, 0, 0, 0, 0, 1, 0, 0, 0, 0, 0, 0, 0, 0, 1, 1,
    0, 0, 0, 0, 0, 0, 0, 1, 0, 0, 0, 0, 0, 0, 0, 0,
    0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 1, 0, 0, 0,
    0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0,
    0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0,
    0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0
]

constant STAGE1_DRIVER_XDIAG_NA: [string] = [
    "mixed `<<`/`>>` and `+`/`-` without parentheses",
    "mixed bitwise `&`/`^`/`|` and shift `<<`/`>>` without parentheses",
    "mixed comparison and bitwise `&`/`^`/`|` without parentheses",
    "mixed `and` and `or` without parentheses",
    "comparison operators cannot be chained in X",
    "unreachable statement after `",
    "empty package pattern",
    "directory `",
    "`",
    "invalid package pattern `",
    "` is not an X source file",
    "`",
    "no X source files matched `",
    "C compiler exited with status ",
    "No such file or directory",
    "the mathematical symbol U+",
    "an underscore in a number must sit between two digits",
    "this number needs at least one digit after its base prefix",
    "this integer literal is too large for a 64-bit integer",
    "a decimal integer may start with 0 only when it is just 0",
    "this float literal is not valid",
    "this escape sequence is incomplete",
    "needs exactly two hexadecimal digits",
    "needs exactly ",
    "this Unicode escape is not a valid Unicode scalar value",
    "is not an escape sequence; use one of",
    "this string literal is not closed; add a closing",
    "a string literal cannot cross a line; close it before the line break",
    "string interpolation is missing its closing",
    "this block comment is not closed; add `*/`",
    "a character literal cannot cross a line; close it with",
    "this character literal is not closed; add",
    "this raw string is not closed; add a closing backtick",
    "a character literal must contain exactly one character before `'`",
    "a character literal must contain exactly one character",
    "a character literal must stay on one line",
    "a single `}}` in a string is not allowed; write `}}}}` for a literal brace",
    "is not X notation; use `until` (exclusive) or `through` (inclusive)",
    "write `x += 1` or `x -= 1`",
    "use the word `and` instead of `&&`",
    "use the word `or` instead of `||`",
    "use `!=` for not-equal comparisons",
    "use `.` instead of `::` to name a member",
    "X has no `:=`; declare a binding with `let name = value`",
    "use `channel.send(value)` and `channel.receive()` instead of `<-`",
    "X has no `&^` operator; combine `&` and `~` explicitly",
    "use the word `not` instead of `!` (X keeps `!=` for not-equal)",
    "cannot appear outside a string or character literal",
    "is not part of the X language here",
    "expected ",
    "expected `>` to close the type arguments, found `>=`",
    "expected a literal",
    "an asm string literal cannot contain interpolation",
    "inline asm `",
    "expected `outputs:`, `inputs:`, or `clobbers:` in inline asm",
    "a one-element tuple with a trailing comma is not part of X",
    "a tuple binding needs at least one name",
    "an empty pattern `()` is not supported",
    "this block is not closed; add `}}`",
    "this `when` block is not closed; add `}}`",
    "this `wait for any` block is not closed; add `}}`",
    "labels belong only before `while`, `loop`, or `for` loops",
    "this record declaration is not closed; add `}}`",
    "this choice declaration is not closed; add `}}`",
    "this variant field list is not closed; add `)`",
    "this interface declaration is not closed; add `}}`",
    "`naked` applies only to function declarations",
    "`module` cannot be exported",
    "`import` cannot be exported",
    "an import path string cannot contain interpolation",
    "`asm` cannot be exported",
    "global asm accepts only a template string",
    "X does not provide `if let`; use `when` with explicit patterns instead",
    "is old X syntax;",
    "a `module` line belongs at the top of the file, before imports and declarations",
    "declares type parameter `",
    "must declare `self` as its first parameter",
    "has duplicate parameter `",
    "parameter count mismatch (interface has",
    "receiver mismatch at parameter",
    "receiver mutability mismatch (interface expects",
    "return type mismatch (interface expects",
    "type mismatch (interface expects",
    "does not implement interface `",
    "has a `where` constraint for `",
    "` constraint with no bound type",
    "has more than one `where` constraint for",
    "cannot take type arguments; write",
    "takes no type arguments but got",
    "type `",
    "declares method `",
    "declares `self` more than once",
    "is declared more than once (first declaration at line",
    "expects `",
    "is private (not exported)",
    "unknown module `",
    "has no type named `",
    "has no function named `",
    "has no symbol named `",
    "has no constant named `",
    "has no choice type named `",
    "unknown module `",
    "unknown module `",
    "duplicate module basename found",
    "circular import involving module `",
    "module name `",
    "cannot read module `",
    "declares itself as `",
    "is already used by another import",
    "is already declared in this block; choose a new name",
    "cannot change `",
    "cannot assign to `",
    "cannot assign to constant `",
    "this method was not declared with `mutable self`",
    "unknown basic type `",
    "a union type cannot be used here directly",
    "a union type needs at least one member",
    "empty union type",
    "takes positional arguments only",
    " expects ",
    "unknown built-in function `",
    "positional arguments must come before named arguments",
    "too many arguments for ",
    " has no parameter named `",
    "the argument for `",
    "missing argument `",
    "unknown name `",
    "`self` can only be used inside a method",
    "`as` needs a single target type, not a union",
    "Channel creation takes no arguments",
    "is a choice type; construct a variant with",
    "unknown function or type `",
    "choice `",
    "cannot send on a receive-only",
    "channel `.send(value)` takes a positional argument",
    "channel `.send(value)` expects exactly one value argument",
    "cannot receive from a send-only",
    "channel `.receive()` takes no arguments",
    "changes its receiver, but",
    "method changes `self`, but this method is not declared with `mutable self`",
    " needs ",
    "`naked_asm` can only be used inside a `naked function`",
    "asm in a naked function cannot have operands or clobbers",
    "an asm output constraint cannot be empty",
    "an asm output constraint must start with",
    "an inline asm output must be a mutable variable",
    "inline asm output `",
    "inline asm output cannot target a captured mutable variable",
    "unknown inline asm output variable `",
    "an asm input constraint cannot be empty",
    "an inline asm operand must be an integer, float, boolean, or character",
    "an asm clobber cannot be empty",
    "an anonymous function cannot declare `self`",
    "anonymous functions with default parameter values are not supported yet",
    "has default parameters and cannot be used as a function value yet",
    "record methods cannot be used as first-class function values yet",
    "`break`/`continue` can only be used inside a loop",
    "no enclosing loop is labeled `",
    "a `for` loop has one or two binding names",
    "a string pattern cannot contain interpolation",
    "must be a qualified type.variant name",
    "write a constructor pattern as",
    "unknown choice type `",
    "has no field named `",
    "too many positional fields for variant `",
    "the left side of an assignment must be",
    "a label can only be attached to a",
    "`concurrently` can only appear inside a function body",
    "`wait for any` needs at least one clause",
    "is declared more than once in this module",
    "constant `",
    "constant `",
    "cyclic type alias involving `",
    "unknown type `",
    "the program needs a `main` function",
    "`let` binding is only allowed with `receive()`",
    "a `wait for any` clause must be a channel",
    "is bound twice in a pattern",
    "is a built-in name and cannot be redeclared",
    "field `",
    "method `",
    "variant `",
    "field `",
    "a naked function needs at least one asm statement",
    "a naked function body may contain only asm statements",
    "`main` must not take parameters",
    "a `when` branch needs at least one pattern",
    "all patterns in one `when` branch must bind the same set of names",
    "internal: "
]

constant STAGE1_DRIVER_XDIAG_NB: [string] = [
    "",
    "",
    "",
    "",
    "",
    "",
    "",
    "` does not exist",
    "` is not a directory",
    "",
    "",
    "` does not exist",
    "",
    "",
    "",
    "",
    "",
    "",
    "",
    "",
    "",
    "",
    "",
    "hexadecimal digits",
    "",
    "",
    "",
    "",
    "",
    "",
    "",
    "",
    "",
    "",
    "",
    "",
    "",
    "",
    "",
    "",
    "",
    "",
    "",
    "",
    "",
    "",
    "",
    "",
    "",
    " here, but found ",
    "",
    "",
    "",
    "is specified more than once",
    "",
    "",
    "",
    "",
    "",
    "",
    "",
    "",
    "",
    "",
    "",
    "",
    "",
    "",
    "",
    "",
    "",
    "",
    "",
    "",
    "",
    "`",
    "",
    "",
    "",
    "",
    "",
    "",
    "record has",
    "missing method",
    "is not one of its type parameters",
    "where",
    "",
    "",
    "",
    "type argument",
    "more than once",
    "",
    "",
    " but got `",
    "",
    " in type `",
    "",
    "",
    "",
    "",
    "",
    " in pattern",
    "`",
    "",
    "",
    "collides between",
    "",
    "",
    "",
    "",
    " because ",
    " because ",
    "",
    "",
    "",
    "",
    "",
    "",
    "",
    " argument",
    "",
    "",
    "",
    "",
    "is given more than once",
    "",
    "",
    "",
    "",
    "",
    "",
    "",
    "has no variant named `",
    "",
    "",
    "",
    "",
    "",
    "",
    "",
    "field",
    "",
    "",
    "",
    "",
    "",
    "must be declared with `let mutable`",
    "",
    "",
    "",
    "",
    "",
    "",
    "",
    "",
    "",
    "",
    "",
    "",
    "",
    "",
    "",
    " in pattern",
    "",
    "",
    "",
    "",
    "",
    "",
    "",
    "cannot refer to itself",
    "before it is defined; move",
    "",
    "`",
    "",
    "",
    "",
    "",
    "",
    "appears twice in record `",
    "appears twice in record `",
    "appears twice in choice `",
    "appears twice in variant `",
    "",
    "",
    "",
    "",
    "",
    ""
]

constant STAGE1_DRIVER_XDIAG_NC: [string] = [
    "",
    "",
    "",
    "",
    "",
    "",
    "",
    "",
    "",
    "",
    "",
    "",
    "",
    "",
    "",
    "",
    "",
    "",
    "",
    "",
    "",
    "",
    "",
    "",
    "",
    "",
    "",
    "",
    "",
    "",
    "",
    "",
    "",
    "",
    "",
    "",
    "",
    "",
    "",
    "",
    "",
    "",
    "",
    "",
    "",
    "",
    "",
    "",
    "",
    "",
    "",
    "",
    "",
    "",
    "",
    "",
    "",
    "",
    "",
    "",
    "",
    "",
    "",
    "",
    "",
    "",
    "",
    "",
    "",
    "",
    "",
    "",
    "",
    "",
    "",
    "more than once",
    "",
    "",
    "",
    "",
    "",
    "",
    "",
    "",
    "",
    "",
    "",
    "",
    "",
    "but got",
    "",
    "",
    "",
    " for an explicit conversion",
    "",
    "module",
    "",
    "",
    "",
    "",
    "",
    "module",
    "",
    "",
    "",
    "",
    "",
    "",
    "",
    "",
    "is not declared with `let mutable`",
    "is not declared with `let mutable`",
    "",
    "",
    "",
    "",
    "",
    "",
    "",
    " given",
    "",
    "",
    "",
    "",
    "",
    "",
    "",
    "",
    "",
    "",
    "",
    "",
    "",
    "",
    "",
    "",
    "",
    "",
    "",
    "",
    "construct it with",
    "",
    "",
    "",
    "",
    "",
    "",
    "",
    "",
    "",
    "",
    "",
    "",
    "",
    "",
    "",
    "",
    "",
    "",
    "",
    "",
    "",
    "",
    "",
    "",
    "",
    "",
    "",
    "",
    "",
    "",
    "",
    "",
    "",
    "",
    "",
    "",
    "",
    "",
    "",
    "",
    "",
    "",
    "",
    "",
    "",
    "",
    "",
    ""
]

constant STAGE1_DRIVER_XDIAG_COUNT: integer = 189
// ---- end Xdiag rules ported from compiler/lib/xdiag.ml ----

record Stage1DriverXdiagClassification {
    code: string,
    category: string,
    help: string,
}

record Stage1DriverJsonRelated {
    file: string,
    line: integer,
    column: integer,
    message: string,
}

record Stage1DriverJsonDiagnostic {
    file: string,
    line: integer,
    column: integer,
    severity: string,
    message: string,
    code: string,
    category: string,
    help: string,
    related: [Stage1DriverJsonRelated],
}

function stage1_driver_xdiag_classification(code: string, category: string, help: string) -> Stage1DriverXdiagClassification {
    return Stage1DriverXdiagClassification(code: code, category: category, help: help)
}

function stage1_driver_xdiag_fallback(phase: string) -> Stage1DriverXdiagClassification {
    if phase == "parse" or phase == "lex" then {
        return stage1_driver_xdiag_classification("XPRS999", "parse", "")
    }
    if phase == "load" or phase == "import" then {
        return stage1_driver_xdiag_classification("XMOD999", "module", "")
    }
    if phase == "interface" then {
        return stage1_driver_xdiag_classification("XIFC999", "interface", "")
    }
    if phase == "lower" then {
        return stage1_driver_xdiag_classification("XLOW999", "lower", "")
    }
    if phase == "vet" then {
        return stage1_driver_xdiag_classification("XVET999", "vet", "")
    }
    if phase == "io" then {
        return stage1_driver_xdiag_classification("XIO001", "io", "Check that the file path exists and is readable.")
    }
    if phase == "cli" then {
        return stage1_driver_xdiag_classification("XCLI999", "cli", "")
    }
    if phase == "build" then {
        return stage1_driver_xdiag_classification("XBLD999", "build", "")
    }
    return stage1_driver_xdiag_classification("XINT999", "internal", "")
}

// Strips the "in module `<name>` (<path>): " wrapper added by the stdlib
// loader, exactly like compiler/lib/xdiag.ml `unwrap_module_wrapper`.
function stage1_driver_xdiag_unwrap(message: string) -> string {
    if strings.starts_with(message, "in module `") then {
        when strings.find(message, "): ") is {
            Option.some(value: index) => {
                return message[from index + 3 until message.length()]
            }
            Option.none => { }
        }
    }
    return message
}

function stage1_driver_xdiag_check(kind: integer, message: string, needle: string) -> boolean {
    if kind == 1 then {
        return strings.contains(message, needle)
    }
    if kind == 2 then {
        return strings.starts_with(message, needle)
    }
    if kind == 3 then {
        return strings.ends_with(message, needle)
    }
    return true
}

function stage1_driver_xdiag_rule_matches(index: integer, message: string) -> boolean {
    if STAGE1_DRIVER_XDIAG_MA[index] != 0 then {
        if not stage1_driver_xdiag_check(STAGE1_DRIVER_XDIAG_MA[index], message, STAGE1_DRIVER_XDIAG_NA[index]) then {
            return false
        }
    }
    if STAGE1_DRIVER_XDIAG_MB[index] != 0 then {
        if not stage1_driver_xdiag_check(STAGE1_DRIVER_XDIAG_MB[index], message, STAGE1_DRIVER_XDIAG_NB[index]) then {
            return false
        }
    }
    if STAGE1_DRIVER_XDIAG_MC[index] != 0 then {
        if not stage1_driver_xdiag_check(STAGE1_DRIVER_XDIAG_MC[index], message, STAGE1_DRIVER_XDIAG_NC[index]) then {
            return false
        }
    }
    return true
}

// Classifies a diagnostic message like compiler/lib/xdiag.ml `classify`.
function stage1_driver_xdiag_classify(message: string, phase: string) -> Stage1DriverXdiagClassification {
    let msg = stage1_driver_xdiag_unwrap(message)
    let mutable i = 0
    while i < STAGE1_DRIVER_XDIAG_COUNT {
        if stage1_driver_xdiag_rule_matches(i, msg) then {
            return stage1_driver_xdiag_classification(STAGE1_DRIVER_XDIAG_CODES[i], STAGE1_DRIVER_XDIAG_CATS[i], STAGE1_DRIVER_XDIAG_HELP[i])
        }
        i += 1
    }
    return stage1_driver_xdiag_fallback(phase)
}

// Parses a decimal integer at `start` in `text`; returns (value, next_index)
// or (-1, start) on failure.  Used for the XIFC018 related location.
function stage1_driver_xdiag_parse_int_at(text: string, start: integer) -> (integer, integer) {
    let n = text.length()
    let mutable i = start
    while i < n and text[i] == ' ' {
        i += 1
    }
    let mutable digits = 0
    let mutable value = 0
    while i < n and text[i] >= '0' and text[i] <= '9' {
        value = value * 10 + ((text[i] as integer) - 48)
        digits += 1
        i += 1
    }
    if digits == 0 then {
        return (-1, start)
    }
    return (value, i)
}

// Mirrors compiler/lib/xdiag.ml `related_from_message`: an XIFC018 message
// naming "first declaration at line <L>, column <C>)" yields one related
// location with the same file.
function stage1_driver_xdiag_related_from_message(file: string, message: string) -> [Stage1DriverJsonRelated] {
    let mutable items: [Stage1DriverJsonRelated] = []
    when strings.find(message, "first declaration at line ") is {
        Option.some(value: index) => {
            let marker = "first declaration at line "
            let start = index + marker.length()
            when stage1_driver_xdiag_parse_int_at(message, start) is {
                (line, after_line) => {
                    if line >= 0 then {
                        let marker = ", column "
                        if strings.starts_with(message[from after_line until message.length()], marker) then {
                            when stage1_driver_xdiag_parse_int_at(message, after_line + marker.length()) is {
                                (column, after_col) => {
                                    if column >= 0 and after_col < message.length() and message[after_col] == ')' then {
                                        items.push(Stage1DriverJsonRelated(file: file, line: line, column: column, message: "first declaration is here"))
                                    }
                                }
                            }
                        }
                    }
                }
            }
        }
        Option.none => { }
    }
    return items
}

function stage1_driver_json_error_diag_phase(file: string, line: integer, column: integer, message: string, phase: string) -> Stage1DriverJsonDiagnostic {
    let cls = stage1_driver_xdiag_classify(message, phase)
    return Stage1DriverJsonDiagnostic(
        file: file,
        line: line,
        column: column,
        severity: "error",
        message: message,
        code: cls.code,
        category: cls.category,
        help: cls.help,
        related: stage1_driver_xdiag_related_from_message(file, message))
}

function stage1_driver_json_error_diag(file: string, line: integer, column: integer, message: string) -> Stage1DriverJsonDiagnostic {
    return stage1_driver_json_error_diag_phase(file, line, column, message, "")
}

// Escapes a string exactly like compiler/lib/xcli_json.ml `escape`.
function stage1_driver_json_escape(text: string) -> string {
    let digits = "0123456789abcdef"
    let mutable out = new_string_builder()
    let mutable i = 0
    while i < text.length() {
        let code = text[i] as integer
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
            out.append("\\u")
            out.append_char(digits[(code >> 12) & 15])
            out.append_char(digits[(code >> 8) & 15])
            out.append_char(digits[(code >> 4) & 15])
            out.append_char(digits[code & 15])
        } else {
            out.append_char(text[i])
        }
        i += 1
    }
    return out.to_string()
}

function stage1_driver_json_related_item(item: Stage1DriverJsonRelated) -> string {
    let mutable out = new_string_builder()
    out.append("{{\"file\":\"")
    out.append(stage1_driver_json_escape(item.file))
    out.append("\",\"line\":")
    out.append(string(item.line))
    out.append(",\"column\":")
    out.append(string(item.column))
    out.append(",\"message\":\"")
    out.append(stage1_driver_json_escape(item.message))
    out.append("\"}}")
    return out.to_string()
}

function stage1_driver_json_diagnostic(diag: Stage1DriverJsonDiagnostic) -> string {
    let mutable out = new_string_builder()
    out.append("{{\"file\":\"")
    out.append(stage1_driver_json_escape(diag.file))
    out.append("\",\"line\":")
    out.append(string(diag.line))
    out.append(",\"column\":")
    out.append(string(diag.column))
    out.append(",\"severity\":\"")
    out.append(stage1_driver_json_escape(diag.severity))
    out.append("\",\"message\":\"")
    out.append(stage1_driver_json_escape(diag.message))
    out.append("\",\"code\":\"")
    out.append(stage1_driver_json_escape(diag.code))
    out.append("\",\"category\":\"")
    out.append(stage1_driver_json_escape(diag.category))
    out.append("\"")
    if diag.help != "" then {
        out.append(",\"help\":\"")
        out.append(stage1_driver_json_escape(diag.help))
        out.append("\"")
    }
    if diag.related.length() > 0 then {
        out.append(",\"related\":[")
        let mutable ri = 0
        while ri < diag.related.length() {
            if ri > 0 then {
                out.append(",")
            }
            out.append(stage1_driver_json_related_item(diag.related[ri]))
            ri += 1
        }
        out.append("]")
    }
    out.append("}}")
    return out.to_string()
}

// Renders the `{"ok":true|false,"diagnostics":[...]}` line (trailing LF)
// exactly like compiler/lib/xcli_json.ml `render`.
function stage1_driver_json_render(ok: boolean, diagnostics: [Stage1DriverJsonDiagnostic]) -> string {
    let mutable out = new_string_builder()
    out.append("{{\"ok\":")
    if ok then {
        out.append("true")
    } else {
        out.append("false")
    }
    out.append(",\"diagnostics\":[")
    let mutable i = 0
    while i < diagnostics.length() {
        if i > 0 then {
            out.append(",")
        }
        out.append(stage1_driver_json_diagnostic(diagnostics[i]))
        i += 1
    }
    out.append("]}}\n")
    return out.to_string()
}

// ---------------------------------------------------------------- toolchain environment

record Stage1DriverEnvVar {
    name: string,
    value: string,
}

function stage1_driver_env_normalize_arch(raw: string) -> string {
    let lower = strings.to_ascii_lower(strings.trim(raw))
    if lower == "" then {
        return "unknown"
    }
    if lower == "x86_64" or lower == "amd64" or lower == "x64" then {
        return "amd64"
    }
    if lower == "aarch64" or lower == "arm64" then {
        return "arm64"
    }
    if lower == "i386" or lower == "i486" or lower == "i586" or lower == "i686" or lower == "x86" then {
        return "x86"
    }
    return lower
}

function stage1_driver_env_current_directory() -> string {
    when os.current_directory() is {
        Result.ok(value: dir) => { return dir }
        Result.error(problem: _e) => { return "." }
    }
    return "."
}

function stage1_driver_env_absolute_path(value: string) -> string {
    if path.is_relative(value) then {
        let cwd = stage1_driver_env_current_directory()
        return path.join([cwd, value])
    }
    return value
}

// True for filesystem roots where path.directory_name cannot move upward
// (`/`, `C:\`, `C:/`, bare drive, or `.`).
function stage1_driver_env_is_root_path(value: string) -> boolean {
    if value == "/" or value == "\\" or value == "." or value == "" then {
        return true
    }
    if value.length() == 2 and value[1] == ':' then {
        return true
    }
    if value.length() == 3 and value[1] == ':' and (value[2] == '/' or value[2] == '\\') then {
        return true
    }
    return false
}

// Mirrors compiler/lib/xcli_env.ml `ancestors dir n`: `dir` plus up to n
// parent directories, stopping when the parent reaches a fixed point.
function stage1_driver_env_ancestors(dir: string, limit: integer) -> [string] {
    let mutable out: [string] = []
    let mutable current = dir
    let mutable remaining = limit
    let mutable running = true
    while running and remaining >= 0 {
        out.push(current)
        if stage1_driver_env_is_root_path(current) then {
            running = false
        } else {
            let parent = path.directory_name(current)
            if parent == current or parent == "." or parent == "" then {
                running = false
            } else {
                current = parent
                remaining -= 1
            }
        }
    }
    return out
}

// Nearest ancestor of the executable directory or cwd containing `stdlib`,
// falling back to cwd (mirrors xcli_env.ml `find_root`).
function stage1_driver_env_find_root() -> string {
    let cwd = stage1_driver_env_current_directory()
    let mutable candidates: [string] = []
    when os.executable_path() is {
        Result.ok(value: exe) => {
            let exe_abs = stage1_driver_env_absolute_path(exe)
            let exe_dir = path.directory_name(exe_abs)
            let exe_bases = stage1_driver_env_ancestors(stage1_driver_env_absolute_path(exe_dir), 12)
            let mutable i = 0
            while i < exe_bases.length() {
                candidates.push(exe_bases[i])
                i += 1
            }
        }
        Result.error(problem: _e) => { }
    }
    let cwd_bases = stage1_driver_env_ancestors(stage1_driver_env_absolute_path(cwd), 12)
    let mutable j = 0
    while j < cwd_bases.length() {
        candidates.push(cwd_bases[j])
        j += 1
    }
    let mutable k = 0
    while k < candidates.length() {
        if filesystem.is_directory(path.join([candidates[k], "stdlib"])) then {
            return candidates[k]
        }
        k += 1
    }
    return cwd
}

function stage1_driver_env_raw(name: string) -> string {
    when os.environment(name) is {
        Option.some(value: raw) => { return raw }
        Option.none => { }
    }
    return ""
}

// Returns the raw value when the variable is set and not whitespace-only.
function stage1_driver_env_nonempty(name: string) -> Option<string> {
    when os.environment(name) is {
        Option.some(value: raw) => {
            if strings.trim(raw) != "" then {
                return Option.some(value: raw)
            }
        }
        Option.none => { }
    }
    return Option.none
}

function stage1_driver_env_stdlib(root: string) -> string {
    when stage1_driver_env_nonempty("X_STDLIB") is {
        Option.some(value: raw) => { return raw }
        Option.none => { }
    }
    return path.join([root, "stdlib"])
}

function stage1_driver_env_cache(root: string) -> string {
    when stage1_driver_env_nonempty("X_CACHE") is {
        Option.some(value: raw) => { return raw }
        Option.none => { }
    }
    return path.join([root, ".xcache"])
}

function stage1_driver_env_cc() -> string {
    when stage1_driver_env_nonempty("X_CC") is {
        Option.some(value: raw) => { return raw }
        Option.none => { }
    }
    if os.is_windows() then {
        return "zig cc"
    }
    return "cc"
}

function stage1_driver_env_xos() -> string {
    if os.is_windows() then {
        return "windows"
    }
    if os.is_linux() then {
        return "linux"
    }
    if os.is_macos() then {
        return "macos"
    }
    return "unix"
}

function stage1_driver_env_xarch() -> string {
    if os.is_windows() then {
        when os.environment("PROCESSOR_ARCHITECTURE") is {
            Option.some(value: raw) => {
                if strings.trim(raw) != "" then {
                    return stage1_driver_env_normalize_arch(raw)
                }
            }
            Option.none => { }
        }
        return "unknown"
    }
    let platform = os.platform()
    return stage1_driver_env_normalize_arch(platform.architecture)
}

function stage1_driver_env_values() -> [Stage1DriverEnvVar] {
    let root = stage1_driver_env_find_root()
    let xos = stage1_driver_env_xos()
    let xarch = stage1_driver_env_xarch()
    let mutable entries: [Stage1DriverEnvVar] = []
    entries.push(Stage1DriverEnvVar(name: "XROOT", value: root))
    entries.push(Stage1DriverEnvVar(name: "XVERSION", value: stage1_driver_version_short()))
    entries.push(Stage1DriverEnvVar(name: "XSTDLIB", value: stage1_driver_env_stdlib(root)))
    entries.push(Stage1DriverEnvVar(name: "XCACHE", value: stage1_driver_env_cache(root)))
    entries.push(Stage1DriverEnvVar(name: "XCC", value: stage1_driver_env_cc()))
    entries.push(Stage1DriverEnvVar(name: "XCFLAGS", value: stage1_driver_env_raw("X_CFLAGS")))
    entries.push(Stage1DriverEnvVar(name: "XOS", value: xos))
    entries.push(Stage1DriverEnvVar(name: "XARCH", value: xarch))
    entries.push(Stage1DriverEnvVar(name: "XTARGET", value: xarch + "-" + xos))
    return entries
}

function stage1_driver_env_find(entries: [Stage1DriverEnvVar], name: string) -> Option<string> {
    let mutable i = 0
    while i < entries.length() {
        if entries[i].name == name then {
            return Option.some(value: entries[i].value)
        }
        i += 1
    }
    return Option.none
}

function stage1_driver_env_lookup(name: string) -> Option<string> {
    return stage1_driver_env_find(stage1_driver_env_values(), name)
}

function stage1_driver_env_format_all(entries: [Stage1DriverEnvVar]) -> string {
    let mutable out = new_string_builder()
    let mutable i = 0
    while i < entries.length() {
        out.append(entries[i].name)
        out.append("=")
        out.append(entries[i].value)
        out.append("\n")
        i += 1
    }
    return out.to_string()
}

function stage1_driver_env_format_values(values: [string]) -> string {
    let mutable out = new_string_builder()
    let mutable i = 0
    while i < values.length() {
        out.append(values[i])
        out.append("\n")
        i += 1
    }
    return out.to_string()
}

// Sorts environment entries by name (OCaml String.compare byte order) and
// removes duplicate names, mirroring bin/x.ml handle_env `emit_json`.
function stage1_driver_env_sort_unique(entries: [Stage1DriverEnvVar]) -> [Stage1DriverEnvVar] {
    let mutable sorted: [Stage1DriverEnvVar] = []
    let mutable i = 0
    while i < entries.length() {
        let item = entries[i]
        let mutable j = sorted.length()
        sorted.push(item)
        while j > 0 and strings.compare(item.name, sorted[j - 1].name) < 0 {
            sorted[j] = sorted[j - 1]
            j -= 1
        }
        sorted[j] = item
        i += 1
    }
    let mutable out: [Stage1DriverEnvVar] = []
    let mutable k = 0
    while k < sorted.length() {
        if k == 0 or sorted[k].name != sorted[k - 1].name then {
            out.push(sorted[k])
        }
        k += 1
    }
    return out
}

// Renders the sorted single-line JSON object for `x env --json` (trailing LF).
function stage1_driver_env_format_json(entries: [Stage1DriverEnvVar]) -> string {
    let unique = stage1_driver_env_sort_unique(entries)
    let mutable out = new_string_builder()
    out.append("{{")
    let mutable i = 0
    while i < unique.length() {
        if i > 0 then {
            out.append(",")
        }
        out.append("\"")
        out.append(stage1_driver_json_escape(unique[i].name))
        out.append("\":\"")
        out.append(stage1_driver_json_escape(unique[i].value))
        out.append("\"")
        i += 1
    }
    out.append("}}\n")
    return out.to_string()
}

// ---------------------------------------------------------------- argument parsing

function stage1_driver_cli_valid_color(value: string) -> boolean {
    return value == "auto" or value == "always" or value == "never"
}

function stage1_driver_cli_is_option(token: string) -> boolean {
    return token.length() > 0 and strings.starts_with(token, "-")
}

record Stage1DriverGlobalStep {
    consumed: integer,
    error: string,
    verbose: boolean,
    quiet: boolean,
    color: string,
}

// Tries to consume one global option at `args[index]`.  `consumed` is 0 when
// the token is not a global option, 1 or 2 when it was consumed, and `error`
// is non-empty for an invalid or value-less option.
function stage1_driver_cli_global_step(args: [string], index: integer) -> Stage1DriverGlobalStep {
    if index < 0 or index >= args.length() then {
        return Stage1DriverGlobalStep(consumed: 0, error: "", verbose: false, quiet: false, color: "")
    }
    let token = args[index]
    if token == "-v" or token == "--verbose" then {
        return Stage1DriverGlobalStep(consumed: 1, error: "", verbose: true, quiet: false, color: "")
    }
    if token == "-q" or token == "--quiet" then {
        return Stage1DriverGlobalStep(consumed: 1, error: "", verbose: false, quiet: true, color: "")
    }
    if token == "--color" then {
        if index + 1 >= args.length() then {
            return Stage1DriverGlobalStep(consumed: 0, error: "option `--color` requires a value", verbose: false, quiet: false, color: "")
        }
        let value = args[index + 1]
        if not stage1_driver_cli_valid_color(value) then {
            return Stage1DriverGlobalStep(consumed: 0, error: "invalid --color value `" + value + "` (expected auto, always, or never)", verbose: false, quiet: false, color: "")
        }
        return Stage1DriverGlobalStep(consumed: 2, error: "", verbose: false, quiet: false, color: value)
    }
    when strings.cut_prefix(token, "--color=") is {
        Option.some(value: value) => {
            if not stage1_driver_cli_valid_color(value) then {
                return Stage1DriverGlobalStep(consumed: 0, error: "invalid --color value `" + value + "` (expected auto, always, or never)", verbose: false, quiet: false, color: "")
            }
            return Stage1DriverGlobalStep(consumed: 1, error: "", verbose: false, quiet: false, color: value)
        }
        Option.none => { }
    }
    return Stage1DriverGlobalStep(consumed: 0, error: "", verbose: false, quiet: false, color: "")
}

record Stage1DriverPrefixArgs {
    remaining: [string],
    error: string,
    verbose: boolean,
}

// Strips leading global options before command dispatch (bin/x.ml
// `strip_leading`).
function stage1_driver_parse_leading_globals(args: [string]) -> Stage1DriverPrefixArgs {
    let mutable i = 0
    let mutable error = ""
    let mutable verbose = false
    while i < args.length() and error == "" {
        let step = stage1_driver_cli_global_step(args, i)
        if step.error != "" then {
            error = step.error
        } else if step.consumed > 0 then {
            if step.verbose then {
                verbose = true
            }
            i += step.consumed
        } else {
            break
        }
    }
    let mutable remaining: [string] = []
    let mutable j = i
    while j < args.length() {
        remaining.push(args[j])
        j += 1
    }
    return Stage1DriverPrefixArgs(remaining: remaining, error: error, verbose: verbose)
}

record Stage1DriverHelpArgs {
    topic: string,
    has_topic: boolean,
    wants_usage: boolean,
    error: string,
    global_error: boolean,
}

// Mirrors bin/x.ml `handle_help`: global options are filtered from anywhere,
// then the first remaining token selects usage, a command topic, or an error.
function stage1_driver_parse_help_args(args: [string]) -> Stage1DriverHelpArgs {
    let mutable filtered: [string] = []
    let mutable i = 0
    let mutable error = ""
    let mutable global_error = false
    while i < args.length() and error == "" {
        let step = stage1_driver_cli_global_step(args, i)
        if step.error != "" then {
            error = step.error
            global_error = true
        } else if step.consumed > 0 then {
            i += step.consumed
        } else {
            filtered.push(args[i])
            i += 1
        }
    }
    if error != "" then {
        return Stage1DriverHelpArgs(topic: "", has_topic: false, wants_usage: false, error: error, global_error: global_error)
    }
    if filtered.length() == 0 then {
        return Stage1DriverHelpArgs(topic: "", has_topic: false, wants_usage: true, error: "", global_error: false)
    }
    if filtered[0] == "-h" or filtered[0] == "--help" then {
        return Stage1DriverHelpArgs(topic: "", has_topic: false, wants_usage: true, error: "", global_error: false)
    }
    if filtered.length() == 1 then {
        return Stage1DriverHelpArgs(topic: filtered[0], has_topic: true, wants_usage: false, error: "", global_error: false)
    }
    return Stage1DriverHelpArgs(topic: "", has_topic: false, wants_usage: false, error: "unexpected argument `" + filtered[1] + "`", global_error: false)
}

record Stage1DriverVersionArgs {
    short: boolean,
    help: boolean,
    error: string,
}

function stage1_driver_parse_version_args(args: [string]) -> Stage1DriverVersionArgs {
    let mutable short = false
    let mutable help = false
    let mutable error = ""
    let mutable i = 0
    while i < args.length() and error == "" and not help {
        let step = stage1_driver_cli_global_step(args, i)
        if step.error != "" then {
            error = step.error
        } else if step.consumed > 0 then {
            i += step.consumed
        } else {
            let token = args[i]
            if token == "--help" or token == "-h" then {
                help = true
            } else if token == "--short" then {
                short = true
                i += 1
            } else if stage1_driver_cli_is_option(token) then {
                error = "unknown option `" + token + "`"
            } else {
                error = "unexpected argument `" + token + "`"
            }
        }
    }
    return Stage1DriverVersionArgs(short: short, help: help, error: error)
}

record Stage1DriverEnvArgs {
    names: [string],
    json: boolean,
    help: boolean,
    error: string,
}

function stage1_driver_parse_env_args(args: [string]) -> Stage1DriverEnvArgs {
    let mutable names: [string] = []
    let mutable json = false
    let mutable help = false
    let mutable error = ""
    let mutable i = 0
    while i < args.length() and error == "" and not help {
        let step = stage1_driver_cli_global_step(args, i)
        if step.error != "" then {
            error = step.error
        } else if step.consumed > 0 then {
            i += step.consumed
        } else {
            let token = args[i]
            if token == "--help" or token == "-h" then {
                help = true
            } else if token == "--json" or token == "-json" then {
                json = true
                i += 1
            } else if stage1_driver_cli_is_option(token) then {
                error = "unknown option `" + token + "`"
            } else {
                names.push(token)
                i += 1
            }
        }
    }
    return Stage1DriverEnvArgs(names: names, json: json, help: help, error: error)
}

record Stage1DriverCheckArgs {
    files: [string],
    json: boolean,
    includes: [string],
    help: boolean,
    error: string,
}

function stage1_driver_parse_check_args(args: [string]) -> Stage1DriverCheckArgs {
    let mutable files: [string] = []
    let mutable json = false
    let mutable includes: [string] = []
    let mutable help = false
    let mutable error = ""
    let mutable i = 0
    while i < args.length() and error == "" and not help {
        let step = stage1_driver_cli_global_step(args, i)
        if step.error != "" then {
            error = step.error
        } else if step.consumed > 0 then {
            i += step.consumed
        } else {
            let token = args[i]
            if token == "--help" or token == "-h" then {
                help = true
            } else if token == "--json" then {
                json = true
                i += 1
            } else if token == "--message-format" then {
                if i + 1 >= args.length() then {
                    error = "option `--message-format` requires a value"
                } else {
                    let value = args[i + 1]
                    if value == "json" then {
                        json = true
                        i += 2
                    } else {
                        error = "unsupported message format `" + value + "` (expected json)"
                    }
                }
            } else if token == "-I" then {
                if i + 1 >= args.length() then {
                    error = "option `-I` requires a value"
                } else {
                    let value = args[i + 1]
                    let dir_error = stage1_driver_include_dir_error(value)
                    if dir_error != "" then {
                        error = dir_error
                    } else {
                        includes = stage1_driver_include_add(includes, value)
                        i += 2
                    }
                }
            } else if token.length() > 2 and strings.starts_with(token, "-I") then {
                when strings.cut_prefix(token, "-I") is {
                    Option.some(value: value) => {
                        let dir_error = stage1_driver_include_dir_error(value)
                        if dir_error != "" then {
                            error = dir_error
                        } else {
                            includes = stage1_driver_include_add(includes, value)
                            i += 1
                        }
                    }
                    Option.none => {
                        error = "unknown option `" + token + "`"
                    }
                }
            } else {
                when strings.cut_prefix(token, "--message-format=") is {
                    Option.some(value: value) => {
                        if value == "json" then {
                            json = true
                            i += 1
                        } else {
                            error = "unsupported message format `" + value + "` (expected json)"
                        }
                    }
                    Option.none => {
                        if stage1_driver_cli_is_option(token) then {
                            error = "unknown option `" + token + "`"
                        } else {
                            files.push(token)
                            i += 1
                        }
                    }
                }
            }
        }
    }
    return Stage1DriverCheckArgs(files: files, json: json, includes: includes, help: help, error: error)
}

record Stage1DriverEmitArgs {
    input: string,
    has_input: boolean,
    output: string,
    has_output: boolean,
    help: boolean,
    error: string,
}

// Parsed options for the `emit-c` and `xir` commands.
function stage1_driver_parse_emit_args(args: [string]) -> Stage1DriverEmitArgs {
    let mutable input = ""
    let mutable has_input = false
    let mutable output = ""
    let mutable has_output = false
    let mutable help = false
    let mutable error = ""
    let mutable i = 0
    while i < args.length() and error == "" and not help {
        let step = stage1_driver_cli_global_step(args, i)
        if step.error != "" then {
            error = step.error
        } else if step.consumed > 0 then {
            i += step.consumed
        } else {
            let token = args[i]
            if token == "--help" or token == "-h" then {
                help = true
            } else if token == "-o" then {
                if i + 1 >= args.length() then {
                    error = "missing output path after `-o`"
                } else if has_output then {
                    error = "duplicate `-o` option"
                } else {
                    output = args[i + 1]
                    has_output = true
                    i += 2
                }
            } else if stage1_driver_cli_is_option(token) then {
                error = "unknown option `" + token + "`"
            } else if not has_input then {
                input = token
                has_input = true
                i += 1
            } else {
                error = "unexpected argument `" + token + "`"
            }
        }
    }
    return Stage1DriverEmitArgs(
        input: input,
        has_input: has_input,
        output: output,
        has_output: has_output,
        help: help,
        error: error)
}

// ---------------------------------------------------------------- Wave 2 CLI helpers
//
// Helpers for the bounded stage0 Wave 2 commands mirrored by stage1:
//   x list, x clean, x init, x new.
// They follow compiler/lib/xcli_{list,clean,init,mod,util}.ml closely and
// live here so the driver selftest bundle can exercise them directly.

record Stage1DriverFilteredArgs {
    args: [string],
    error: string,
    verbose: boolean,
}

// Mirrors bin/x.ml `filter_globals`: removes global options anywhere in the
// argument list, failing on the first invalid or value-less global option.
function stage1_driver_filter_globals(args: [string]) -> Stage1DriverFilteredArgs {
    let mutable out: [string] = []
    let mutable i = 0
    let mutable error = ""
    let mutable verbose = false
    while i < args.length() and error == "" {
        let step = stage1_driver_cli_global_step(args, i)
        if step.error != "" then {
            error = step.error
        } else if step.consumed > 0 then {
            if step.verbose then {
                verbose = true
            }
            i += step.consumed
        } else {
            out.push(args[i])
            i += 1
        }
    }
    return Stage1DriverFilteredArgs(args: out, error: error, verbose: verbose)
}

// ---- list / clean / init argument parsing ------------------------------

record Stage1DriverListArgs {
    path: string,
    has_path: boolean,
    json: boolean,
    module_manifest: boolean,
    help: boolean,
    error: string,
}

function stage1_driver_parse_list_args(args: [string]) -> Stage1DriverListArgs {
    let mutable path = ""
    let mutable has_path = false
    let mutable json = false
    let mutable module_manifest = false
    let mutable help = false
    let mutable error = ""
    let mutable i = 0
    while i < args.length() and error == "" and not help {
        let token = args[i]
        if token == "--help" or token == "-h" then {
            help = true
        } else if token == "--json" then {
            json = true
            i += 1
        } else if token == "-m" then {
            module_manifest = true
            i += 1
        } else if stage1_driver_cli_is_option(token) then {
            error = "unknown option `" + token + "`"
        } else if not has_path then {
            path = token
            has_path = true
            i += 1
        } else {
            error = "unexpected argument `" + token + "`"
        }
    }
    return Stage1DriverListArgs(
        path: path,
        has_path: has_path,
        json: json,
        module_manifest: module_manifest,
        help: help,
        error: error)
}

record Stage1DriverCleanArgs {
    dry_run: boolean,
    help: boolean,
    error: string,
}

function stage1_driver_parse_clean_args(args: [string]) -> Stage1DriverCleanArgs {
    let mutable dry_run = false
    let mutable help = false
    let mutable error = ""
    let mutable i = 0
    while i < args.length() and error == "" and not help {
        let token = args[i]
        if token == "--help" or token == "-h" then {
            help = true
        } else if token == "--dry-run" or token == "-n" then {
            dry_run = true
            i += 1
        } else if stage1_driver_cli_is_option(token) then {
            error = "unknown option `" + token + "`"
        } else {
            error = "unexpected argument `" + token + "`"
        }
    }
    return Stage1DriverCleanArgs(dry_run: dry_run, help: help, error: error)
}

record Stage1DriverInitArgs {
    target: string,
    has_target: boolean,
    force: boolean,
    help: boolean,
    error: string,
}

function stage1_driver_parse_init_args(args: [string]) -> Stage1DriverInitArgs {
    let mutable target = ""
    let mutable has_target = false
    let mutable force = false
    let mutable help = false
    let mutable error = ""
    let mutable i = 0
    while i < args.length() and error == "" and not help {
        let token = args[i]
        if token == "--help" or token == "-h" then {
            help = true
        } else if token == "--force" then {
            force = true
            i += 1
        } else if stage1_driver_cli_is_option(token) then {
            error = "unknown option `" + token + "`"
        } else if not has_target then {
            target = token
            has_target = true
            i += 1
        } else {
            error = "unexpected argument `" + token + "`"
        }
    }
    return Stage1DriverInitArgs(
        target: target,
        has_target: has_target,
        force: force,
        help: help,
        error: error)
}

// ---- path helpers -------------------------------------------------------

function stage1_driver_normalize_slashes(value: string) -> string {
    let length = value.length()
    let mutable out = new_string_builder()
    let mutable i = 0
    while i < length {
        let ch = value[i]
        if ch == '\\' then {
            out.append_char('/')
        } else {
            out.append_char(ch)
        }
        i += 1
    }
    return out.to_string()
}

function stage1_driver_strip_trailing_seps(value: string) -> string {
    let mutable current = value
    let mutable running = true
    while running {
        let length = current.length()
        if length > 1 and (current[length - 1] == '/' or current[length - 1] == '\\') then {
            let trimmed = current[from 0 until length - 1]
            if trimmed.length() == 0 or (trimmed.length() == 2 and trimmed[1] == ':') then {
                running = false
            } else {
                current = trimmed
            }
        } else {
            running = false
        }
    }
    return current
}

function stage1_driver_collapse_path(value: string) -> string {
    let normalized = stage1_driver_normalize_slashes(value)
    let length = normalized.length()
    let mutable drive = ""
    if length >= 2 and normalized[1] == ':' then {
        drive = normalized[from 0 until 2]
    }
    let mutable rest = normalized
    if drive != "" then {
        rest = normalized[from 2 until length]
    }
    let is_abs = rest.length() > 0 and rest[0] == '/'
    let parts = strings.split(rest, "/")
    let mutable stack: [string] = []
    let mutable i = 0
    while i < parts.length() {
        let part = parts[i]
        if part == ".." then {
            if stack.length() > 0 then {
                stack.pop()
            }
        } else if part != "" and part != "." then {
            stack.push(part)
        }
        i += 1
    }
    let mutable body = new_string_builder()
    let mutable j = 0
    while j < stack.length() {
        if j > 0 then {
            body.append("/")
        }
        body.append(stack[j])
        j += 1
    }
    let body_text = body.to_string()
    if drive != "" then {
        let mutable base = drive
        if is_abs then {
            base = drive + "/"
        }
        if body_text == "" then {
            return base
        }
        return base + body_text
    }
    if is_abs then {
        return "/" + body_text
    }
    return body_text
}

function stage1_driver_absolute_posix_at(value: string, cwd: string) -> string {
    let mutable absolute = value
    if path.is_relative(value) then {
        absolute = path.join([cwd, value])
    }
    let stripped = stage1_driver_strip_trailing_seps(absolute)
    let slashed = stage1_driver_normalize_slashes(stripped)
    return stage1_driver_collapse_path(slashed)
}

function stage1_driver_absolute_posix(value: string) -> string {
    return stage1_driver_absolute_posix_at(value, stage1_driver_env_current_directory())
}

function stage1_driver_posix_basename(value: string) -> string {
    let slashed = stage1_driver_normalize_slashes(value)
    when strings.last_index_char(slashed, '/') is {
        Option.some(value: index) => {
            return slashed[from index + 1 until slashed.length()]
        }
        Option.none => { return slashed }
    }
    return slashed
}

function stage1_driver_join_posix(dir: string, name: string) -> string {
    if dir == "" then {
        return name
    }
    let length = dir.length()
    if length > 0 and dir[length - 1] == '/' then {
        return dir + name
    }
    return dir + "/" + name
}

function stage1_driver_join_display(dir: string, name: string) -> string {
    if dir == "" or dir == "." then {
        return name
    }
    let length = dir.length()
    if length > 0 and (dir[length - 1] == '/' or dir[length - 1] == '\\') then {
        return dir + name
    }
    return path.join([dir, name])
}

function stage1_driver_posix_parent(value: string) -> string {
    let length = value.length()
    if length == 0 then {
        return "."
    }
    if length == 1 and value[0] == '/' then {
        return value
    }
    if length == 3 and value[1] == ':' and value[2] == '/' then {
        return value
    }
    when strings.last_index_char(value, '/') is {
        Option.some(value: index) => {
            if index == 0 then {
                return "/"
            }
            if index == 2 and length >= 3 and value[1] == ':' then {
                return value[from 0 until 3]
            }
            return value[from 0 until index]
        }
        Option.none => { return "." }
    }
    return "."
}

function stage1_driver_absolute_native_at(value: string, cwd: string) -> string {
    let mutable absolute = value
    if path.is_relative(value) then {
        absolute = path.join([cwd, value])
    }
    return stage1_driver_strip_trailing_seps(absolute)
}

function stage1_driver_absolute_native(value: string) -> string {
    return stage1_driver_absolute_native_at(value, stage1_driver_env_current_directory())
}

// ---- x.mod manifest helpers (xcli_mod.ml) -------------------------------

record Stage1DriverManifest {
    path: string,
    dir: string,
    version: Option<string>,
    requires: [string],
}

function stage1_driver_mod_allowed_char(code: integer) -> boolean {
    return ((code >= 97 and code <= 122)
        or (code >= 65 and code <= 90)
        or (code >= 48 and code <= 57)
        or code == 95 or code == 45 or code == 46 or code == 47)
}

function stage1_driver_mod_allowed_version_char(code: integer) -> boolean {
    return ((code >= 97 and code <= 122)
        or (code >= 65 and code <= 90)
        or (code >= 48 and code <= 57)
        or code == 46 or code == 45 or code == 95 or code == 43)
}

function stage1_driver_mod_validate_path(value: string) -> Result<unit, string> {
    if value == "" then {
        return Result.error(problem: "module path must not be empty")
    }
    let mutable i = 0
    while i < value.length() {
        if not stage1_driver_mod_allowed_char(value[i] as integer) then {
            return Result.error(problem:
                "module path contains invalid characters (allowed: letters, digits, _ - . /)")
        }
        i += 1
    }
    if value[0] == '/' then {
        return Result.error(problem: "module path must not start with `/`")
    }
    if value[value.length() - 1] == '/' then {
        return Result.error(problem: "module path must not end with `/`")
    }
    if strings.contains(value, "//") then {
        return Result.error(problem: "module path must not contain `//`")
    }
    let segments = strings.split(value, "/")
    let mutable j = 0
    while j < segments.length() {
        if segments[j] == "." or segments[j] == ".." then {
            return Result.error(problem: "module path must not contain `.` or `..` segments")
        }
        j += 1
    }
    let mutable k = 0
    while k < segments.length() {
        if segments[k] == "" then {
            return Result.error(problem: "module path must not contain empty segments")
        }
        k += 1
    }
    return Result.ok(value: ())
}

function stage1_driver_mod_validate_version(value: string) -> Result<unit, string> {
    if value == "" then {
        return Result.error(problem: "version must not be empty")
    }
    let mutable i = 0
    while i < value.length() {
        if not stage1_driver_mod_allowed_version_char(value[i] as integer) then {
            return Result.error(problem:
                "version contains invalid characters (allowed: letters, digits, . - _ +)")
        }
        i += 1
    }
    return Result.ok(value: ())
}

function stage1_driver_mod_strip_comment(line: string) -> string {
    let length = line.length()
    let mutable i = 0
    while i + 1 < length {
        if line[i] == '/' and line[i + 1] == '/' then {
            let mutable starts_comment = false
            if i == 0 then {
                starts_comment = true
            } else if line[i - 1] == ' ' or line[i - 1] == '\t' then {
                starts_comment = true
            }
            if starts_comment then {
                return line[from 0 until i]
            }
        }
        i += 1
    }
    return line
}

function stage1_driver_mod_words_of_line(line: string) -> [string] {
    let length = line.length()
    let mutable out: [string] = []
    let mutable i = 0
    while i < length {
        while i < length and (line[i] == ' ' or line[i] == '\t') {
            i += 1
        }
        let start = i
        while i < length and line[i] != ' ' and line[i] != '\t' {
            i += 1
        }
        if i > start then {
            out.push(line[from start until i])
        }
    }
    return out
}

function stage1_driver_normalize_newlines(text: string) -> string {
    let length = text.length()
    let mutable out = new_string_builder()
    let mutable i = 0
    while i < length {
        let ch = text[i]
        if ch == '\r' then {
            out.append_char('\n')
            if i + 1 < length and text[i + 1] == '\n' then {
                i += 1
            }
        } else {
            out.append_char(ch)
        }
        i += 1
    }
    return out.to_string()
}

function stage1_driver_split_lines(text: string) -> [string] {
    let normalized = stage1_driver_normalize_newlines(text)
    let parts = strings.split(normalized, "\n")
    let count = parts.length()
    let mutable limit = count
    if count > 0 and parts[count - 1] == "" then {
        limit = count - 1
    }
    let mutable out: [string] = []
    let mutable i = 0
    while i < limit {
        out.push(parts[i])
        i += 1
    }
    return out
}

function stage1_driver_mod_error(line: integer, message: string) -> string {
    return "x.mod:" + string(line) + ": error: " + message
}

function stage1_driver_mod_parse_string(text: string, dir: string) -> Result<Stage1DriverManifest, string> {
    let lines = stage1_driver_split_lines(text)
    let mutable nlines = lines.length()
    if nlines == 0 then {
        nlines = 1
    }
    let mutable has_path = false
    let mutable path_value = ""
    let mutable has_version = false
    let mutable version_value = ""
    let mutable requires: [string] = []
    let mutable error = ""
    let mutable index = 0
    while index < lines.length() and error == "" {
        let lineno = index + 1
        let stripped = stage1_driver_mod_strip_comment(lines[index])
        let line = strings.trim(stripped)
        if line != "" then {
            let words = stage1_driver_mod_words_of_line(line)
            if words.length() > 0 then {
                let directive = words[0]
                if directive == "module" then {
                    if words.length() == 1 then {
                        error = stage1_driver_mod_error(lineno, "missing module path after `module`")
                    } else if words.length() > 2 then {
                        error = stage1_driver_mod_error(lineno,
                            "unexpected token `" + words[1] + "` after module path")
                    } else if has_path then {
                        error = stage1_driver_mod_error(lineno, "duplicate `module` directive")
                    } else {
                        let candidate = words[1]
                        when stage1_driver_mod_validate_path(candidate) is {
                            Result.ok(value: _) => {
                                has_path = true
                                path_value = candidate
                            }
                            Result.error(problem: reason) => {
                                error = stage1_driver_mod_error(lineno,
                                    "invalid module path `" + candidate + "`: " + reason)
                            }
                        }
                    }
                } else if directive == "x" then {
                    if words.length() == 1 then {
                        error = stage1_driver_mod_error(lineno, "missing version after `x`")
                    } else if words.length() > 2 then {
                        error = stage1_driver_mod_error(lineno,
                            "unexpected token `" + words[1] + "` after version")
                    } else if has_version then {
                        error = stage1_driver_mod_error(lineno, "duplicate `x` directive")
                    } else {
                        let candidate = words[1]
                        when stage1_driver_mod_validate_version(candidate) is {
                            Result.ok(value: _) => {
                                has_version = true
                                version_value = candidate
                            }
                            Result.error(problem: reason) => {
                                error = stage1_driver_mod_error(lineno,
                                    "invalid version `" + candidate + "`: " + reason)
                            }
                        }
                    }
                } else if directive == "require" then {
                    if words.length() == 1 then {
                        error = stage1_driver_mod_error(lineno, "missing module path after `require`")
                    } else if words.length() > 2 then {
                        error = stage1_driver_mod_error(lineno,
                            "unexpected token `" + words[1] + "` after require module path")
                    } else {
                        let candidate = words[1]
                        when stage1_driver_mod_validate_path(candidate) is {
                            Result.ok(value: _) => {
                                requires.push(candidate)
                            }
                            Result.error(problem: reason) => {
                                error = stage1_driver_mod_error(lineno,
                                    "invalid module path `" + candidate + "`: " + reason)
                            }
                        }
                    }
                } else {
                    error = stage1_driver_mod_error(lineno,
                        "unknown directive `" + directive + "`")
                }
            }
        }
        index += 1
    }
    if error != "" then {
        return Result.error(problem: error)
    }
    if not has_path then {
        return Result.error(problem:
            stage1_driver_mod_error(nlines, "missing `module` directive"))
    }
    let mutable version_opt: Option<string> = Option.none
    if has_version then {
        version_opt = Option.some(value: version_value)
    }
    return Result.ok(value: Stage1DriverManifest(
        path: path_value,
        dir: dir,
        version: version_opt,
        requires: requires))
}

function stage1_driver_mod_render(path: string, version: Option<string>, requires: [string]) -> string {
    let mutable out = new_string_builder()
    out.append("module " + path + "\n")
    let mutable has_version = false
    let mutable version_text = ""
    when version is {
        Option.some(value: value) => {
            has_version = true
            version_text = value
        }
        Option.none => { }
    }
    if has_version or requires.length() > 0 then {
        out.append("\n")
        if has_version then {
            out.append("x " + version_text + "\n")
        }
        let mutable i = 0
        while i < requires.length() {
            out.append("require " + requires[i] + "\n")
            i += 1
        }
    }
    return out.to_string()
}

function stage1_driver_mod_manifest_output(manifest: Stage1DriverManifest, json: boolean) -> string {
    if not json then {
        return manifest.path + "\n"
    }
    let mutable version_text = ""
    when manifest.version is {
        Option.some(value: value) => { version_text = value }
        Option.none => { }
    }
    let mutable out = new_string_builder()
    out.append("{{\"path\":\"")
    out.append(stage1_driver_json_escape(manifest.path))
    out.append("\",\"dir\":\"")
    out.append(stage1_driver_json_escape(manifest.dir))
    out.append("\",\"version\":\"")
    out.append(stage1_driver_json_escape(version_text))
    out.append("\"}}\n")
    return out.to_string()
}

function stage1_driver_find_nearest_manifest_from(start: string, cwd: string) -> Result<Stage1DriverManifest, string> {
    let start_abs = stage1_driver_absolute_posix_at(start, cwd)
    let mutable current = start_abs
    let mutable found = false
    let mutable manifest_path = ""
    let mutable manifest_dir = ""
    let mutable running = true
    while running and not found {
        let candidate = stage1_driver_join_posix(current, "x.mod")
        if filesystem.exists(candidate) then {
            found = true
            manifest_path = candidate
            manifest_dir = current
        } else {
            let parent = stage1_driver_posix_parent(current)
            if parent == current then {
                running = false
            } else {
                current = parent
            }
        }
    }
    if not found then {
        return Result.error(problem: "no x.mod found")
    }
    when filesystem.read_text(manifest_path) is {
        Result.ok(value: text) => {
            return stage1_driver_mod_parse_string(text, manifest_dir)
        }
        Result.error(problem: e) => {
            return Result.error(problem:
                "x.mod: error: cannot read `" + manifest_path + "`: " + e.message)
        }
    }
    return Result.error(problem: "unreachable")
}

function stage1_driver_find_nearest_manifest(start: string) -> Result<Stage1DriverManifest, string> {
    return stage1_driver_find_nearest_manifest_from(start, stage1_driver_env_current_directory())
}

// ---- list collection ----------------------------------------------------

function stage1_driver_strip_x_suffix(value: string) -> string {
    if strings.ends_with(value, ".x") then {
        return value[from 0 until value.length() - 2]
    }
    return value
}

function stage1_driver_list_sort_strings(items: [string]) -> [string] {
    let mutable copy: [string] = []
    let mutable i = 0
    while i < items.length() {
        copy.push(items[i])
        i += 1
    }
    filesystem.sort_strings(copy)
    return copy
}

function stage1_driver_list_collect_x(dir: string, rel: string, strip_ext: boolean, mutable acc: [string]) -> Result<unit, string> {
    when filesystem.list_directory(dir) is {
        Result.ok(value: entries) => {
            let mutable names: [string] = []
            let mutable i = 0
            while i < entries.length() {
                names.push(entries[i].name)
                i += 1
            }
            filesystem.sort_strings(names)
            let mutable j = 0
            while j < names.length() {
                let entry = names[j]
                let child = path.join([dir, entry])
                let mutable rel_path = entry
                if rel != "" then {
                    rel_path = rel + "/" + entry
                }
                if filesystem.is_directory(child) then {
                    when stage1_driver_list_collect_x(child, rel_path, strip_ext, acc) is {
                        Result.ok(value: _) => { }
                        Result.error(problem: message) => {
                            return Result.error(problem: message)
                        }
                    }
                } else if strings.ends_with(entry, ".x") then {
                    let mutable name = rel_path
                    if strip_ext then {
                        name = stage1_driver_strip_x_suffix(rel_path)
                    }
                    acc.push(name)
                }
                j += 1
            }
            return Result.ok(value: ())
        }
        Result.error(problem: e) => {
            return Result.error(problem: e.message)
        }
    }
    return Result.error(problem: "unreachable")
}

function stage1_driver_list_stdlib_items(root: string) -> Result<[string], string> {
    if not filesystem.is_directory(root) then {
        return Result.error(problem:
            "standard library directory `" + root + "` does not exist")
    }
    let mutable acc: [string] = []
    when stage1_driver_list_collect_x(root, "", true, acc) is {
        Result.ok(value: _) => {
            return Result.ok(value: stage1_driver_list_sort_strings(acc))
        }
        Result.error(problem: message) => {
            return Result.error(problem: message)
        }
    }
    return Result.error(problem: "unreachable")
}

function stage1_driver_list_path_items(value: string) -> Result<[string], string> {
    if not filesystem.exists(value) then {
        return Result.error(problem: "path `" + value + "` does not exist")
    }
    if filesystem.is_directory(value) then {
        let mutable acc: [string] = []
        when stage1_driver_list_collect_x(value, "", false, acc) is {
            Result.ok(value: _) => {
                return Result.ok(value: stage1_driver_list_sort_strings(acc))
            }
            Result.error(problem: message) => {
                return Result.error(problem: message)
            }
        }
        return Result.error(problem: "unreachable")
    }
    let base = stage1_driver_posix_basename(value)
    let name = stage1_driver_strip_x_suffix(base)
    let mutable items: [string] = []
    items.push(name)
    return Result.ok(value: items)
}

function stage1_driver_list_output(items: [string], json: boolean) -> string {
    let mutable out = new_string_builder()
    if json then {
        out.append("[")
        let mutable i = 0
        while i < items.length() {
            if i > 0 then {
                out.append(",")
            }
            out.append("\"")
            out.append(stage1_driver_json_escape(items[i]))
            out.append("\"")
            i += 1
        }
        out.append("]\n")
    } else {
        let mutable j = 0
        while j < items.length() {
            out.append(items[j])
            out.append("\n")
            j += 1
        }
    }
    return out.to_string()
}

// ---- clean safety helpers ----------------------------------------------

function stage1_driver_normalize_for_compare_at(value: string, cwd: string) -> string {
    let mutable absolute = value
    if path.is_relative(value) then {
        absolute = path.join([cwd, value])
    }
    let slashed = stage1_driver_normalize_slashes(absolute)
    let mutable drive = ""
    let mutable rest = slashed
    if slashed.length() >= 2 and slashed[1] == ':' then {
        drive = slashed[from 0 until 2]
        rest = slashed[from 2 until slashed.length()]
    }
    let is_abs = rest.length() > 0 and rest[0] == '/'
    let parts = strings.split(rest, "/")
    let mutable stack: [string] = []
    let mutable i = 0
    while i < parts.length() {
        let part = parts[i]
        if part == ".." then {
            if stack.length() > 0 then {
                stack.pop()
            }
        } else if part != "" and part != "." then {
            stack.push(part)
        }
        i += 1
    }
    let mutable body_builder = new_string_builder()
    let mutable j = 0
    while j < stack.length() {
        if j > 0 then {
            body_builder.append("/")
        }
        body_builder.append(stack[j])
        j += 1
    }
    let body = body_builder.to_string()
    let mutable prefixed = body
    if drive != "" then {
        prefixed = drive + "/" + body
    } else if is_abs then {
        prefixed = "/" + body
    }
    let mutable result = prefixed
    if prefixed == "" then {
        result = "/"
    } else if (prefixed.length() > 1 and prefixed[prefixed.length() - 1] == '/'
        and not (prefixed.length() == 3 and prefixed[1] == ':')) then {
        result = prefixed[from 0 until prefixed.length() - 1]
    }
    if os.is_windows() then {
        return strings.to_ascii_lower(result)
    }
    return result
}

function stage1_driver_normalize_for_compare(value: string) -> string {
    return stage1_driver_normalize_for_compare_at(value, stage1_driver_env_current_directory())
}

function stage1_driver_clean_is_root_like(norm: string) -> boolean {
    if norm == "" or norm == "/" then {
        return true
    }
    if norm.length() == 3 and norm[1] == ':' and norm[2] == '/' then {
        return true
    }
    if norm.length() == 2 and norm[1] == ':' then {
        return true
    }
    return false
}

function stage1_driver_clean_same_or_ancestor(ancestor: string, path: string) -> boolean {
    if ancestor == path then {
        return true
    }
    let mutable prefix = ancestor + "/"
    if strings.ends_with(ancestor, "/") then {
        prefix = ancestor
    }
    return strings.starts_with(path, prefix)
}

function stage1_driver_clean_is_unsafe(raw: string, norm: string, cwd: string, root: string, stdlib: string) -> boolean {
    let trimmed = strings.trim(raw)
    if trimmed == "" or trimmed == "." then {
        return true
    }
    if stage1_driver_clean_is_root_like(norm) then {
        return true
    }
    let cwd_norm = stage1_driver_normalize_for_compare_at(cwd, cwd)
    let root_norm = stage1_driver_normalize_for_compare_at(root, cwd)
    let stdlib_norm = stage1_driver_normalize_for_compare_at(stdlib, cwd)
    if stage1_driver_clean_same_or_ancestor(norm, cwd_norm) then {
        return true
    }
    if stage1_driver_clean_same_or_ancestor(norm, root_norm) then {
        return true
    }
    if stage1_driver_clean_same_or_ancestor(norm, stdlib_norm) then {
        return true
    }
    return false
}

// ---- init / new scaffolding --------------------------------------------

function stage1_driver_scaffold_main_source() -> string {
    return `module main

export function main() {
    print("hello, X")
}
`
}

function stage1_driver_scaffold_at(dir: string, force: boolean, cwd: string) -> Result<string, string> {
    if filesystem.exists(dir) then {
        if not filesystem.is_directory(dir) then {
            return Result.error(problem: "`" + dir + "` exists and is not a directory")
        }
        when filesystem.list_directory(dir) is {
            Result.ok(value: entries) => {
                if entries.length() > 0 and not force then {
                    return Result.error(problem:
                        "directory `" + dir + "` is not empty; use --force to write main.x anyway")
                }
            }
            Result.error(problem: e) => {
                return Result.error(problem: e.message)
            }
        }
    } else {
        when filesystem.create_directories(dir) is {
            Result.ok(value: _) => { }
            Result.error(problem: e) => {
                return Result.error(problem:
                    "cannot create directory `" + dir + "`: " + e.message)
            }
        }
    }
    let file_path = stage1_driver_join_display(dir, "main.x")
    let manifest_path = stage1_driver_join_display(dir, "x.mod")
    let module_name = stage1_driver_mod_default_module_name_at(dir, cwd)
    let manifest_source = stage1_driver_mod_render(
        module_name,
        Option.some(value: stage1_driver_version_short()),
        [])
    when filesystem.write_text(file_path, stage1_driver_scaffold_main_source()) is {
        Result.ok(value: _) => { }
        Result.error(problem: e) => {
            return Result.error(problem: "cannot write `" + file_path + "`: " + e.message)
        }
    }
    when filesystem.write_text(manifest_path, manifest_source) is {
        Result.ok(value: _) => { }
        Result.error(problem: e) => {
            return Result.error(problem: "cannot write `" + manifest_path + "`: " + e.message)
        }
    }
    return Result.ok(value: "created " + file_path + "\ncreated " + manifest_path + "\n")
}

function stage1_driver_scaffold(dir: string, force: boolean) -> Result<string, string> {
    return stage1_driver_scaffold_at(dir, force, stage1_driver_env_current_directory())
}

// Sanitizes a directory basename into a module path segment, byte-wise like
// xcli_mod.ml `sanitize_module_name`.
function stage1_driver_mod_sanitize_name(raw: string) -> string {
    let data = bytes.from_string(raw)
    let total = bytes.length(data)
    let mutable out = new_string_builder()
    let mutable i = 0
    while i < total {
        when bytes.get(data, i) is {
            Option.some(value: byte_value) => {
                if stage1_driver_mod_allowed_char(byte_value) and byte_value != 47 then {
                    out.append_char(byte_value as character)
                } else {
                    out.append_char('_')
                }
            }
            Option.none => { }
        }
        i += 1
    }
    let result = out.to_string()
    if result == "" or result == "." or result == ".." then {
        return "module"
    }
    return result
}

function stage1_driver_mod_default_module_name_at(dir: string, cwd: string) -> string {
    let absolute = stage1_driver_absolute_posix_at(dir, cwd)
    let base = stage1_driver_posix_basename(absolute)
    return stage1_driver_mod_sanitize_name(base)
}

// ---------------------------------------------------------------- build/run helpers
//
// Pure-ish helpers for `x build` and `x run` mirroring compiler/lib/xcli_env.ml
// (C compiler argv), compiler/bin/x.ml handle_build/handle_run (option parsing,
// output path resolution, validation) and compiler/lib/xcli_pkg.ml (package
// pattern expansion).  Process execution and file I/O stay in stage1_main.x.

function stage1_driver_is_trim_space(ch: character) -> boolean {
    let code = ch as integer
    return code == 32 or code == 9 or code == 10 or code == 12 or code == 13
}

// Mirrors Xcli_env.split_words: trim (OCaml String.trim), split on ASCII
// spaces, drop empty tokens.
function stage1_driver_split_words(text: string) -> [string] {
    let length = text.length()
    let mutable start = 0
    while start < length and stage1_driver_is_trim_space(text[start]) {
        start += 1
    }
    let mutable stop = length
    while stop > start and stage1_driver_is_trim_space(text[stop - 1]) {
        stop -= 1
    }
    let mutable out: [string] = []
    if start >= stop then {
        return out
    }
    let trimmed = text[from start until stop]
    let parts = strings.split(trimmed, " ")
    let mutable i = 0
    while i < parts.length() {
        if parts[i] != "" then {
            out.push(parts[i])
        }
        i += 1
    }
    return out
}

function stage1_driver_host_triple() -> string {
    let xos = stage1_driver_env_xos()
    let xarch = stage1_driver_env_xarch()
    if xos == "windows" and xarch == "amd64" then {
        return "x86_64-windows-gnu"
    }
    if xos == "windows" and xarch == "arm64" then {
        return "aarch64-windows-gnu"
    }
    if xos == "linux" and xarch == "amd64" then {
        return "x86_64-linux-gnu"
    }
    if xos == "linux" and xarch == "arm64" then {
        return "aarch64-linux-gnu"
    }
    if xos == "macos" and xarch == "amd64" then {
        return "x86_64-macos"
    }
    if xos == "macos" and xarch == "arm64" then {
        return "aarch64-macos"
    }
    return xarch + "-" + xos
}

function stage1_driver_target_supported(triple: string) -> boolean {
    if triple == "x86_64-windows-gnu" then {
        return true
    }
    if triple == "x86_64-linux-gnu" then {
        return true
    }
    if triple == "aarch64-linux-gnu" then {
        return true
    }
    if triple == "aarch64-macos" then {
        return true
    }
    if triple == "x86_64-macos" then {
        return true
    }
    return false
}

// Mirrors Xcli_env.resolve_target: "host" resolves to the host triple and
// listed triples pass through; anything else is returned unchanged in Error.
function stage1_driver_resolve_target(raw: string) -> Result<string, string> {
    if raw == "host" then {
        return Result.ok(value: stage1_driver_host_triple())
    }
    if stage1_driver_target_supported(raw) then {
        return Result.ok(value: raw)
    }
    return Result.error(problem: raw)
}

function stage1_driver_target_is_windows(target: Option<string>) -> boolean {
    when target is {
        Option.some(value: triple) => {
            let parts = strings.split(triple, "-")
            let mutable i = 0
            while i < parts.length() {
                if parts[i] == "windows" then {
                    return true
                }
                i += 1
            }
            return false
        }
        Option.none => {
            return os.is_windows()
        }
    }
    return os.is_windows()
}

record Stage1DriverCompileArgv {
    program: string,
    arguments: [string],
}

// Mirrors Xcli_env.compile_argv: pre @ target_args @ base flags @ debug @
// user cflags @ c_compile_args @ mode flag @ c_file -o out_file @
// c_link_args @ link libs.  `mode` is "link", "compile" (-c), or "asm" (-S);
// only link adds the link libraries.  Pass-through compile flags go before
// the generated C input and link flags after `-o out_file` in every mode.
function stage1_driver_compile_argv_mode_passthrough(cc: string, cflags: string, opt_level: string, debug: boolean, target: Option<string>, mode: string, c_file: string, out_file: string, c_compile_args: [string], c_link_args: [string]) -> Stage1DriverCompileArgv {
    let tokens = stage1_driver_split_words(cc)
    let mutable program = "cc"
    let mutable pre: [string] = []
    if tokens.length() > 0 then {
        program = tokens[0]
        let mutable i = 1
        while i < tokens.length() {
            pre.push(tokens[i])
            i += 1
        }
    }
    let mutable args: [string] = []
    let mutable pre_index = 0
    while pre_index < pre.length() {
        args.push(pre[pre_index])
        pre_index += 1
    }
    let host = stage1_driver_host_triple()
    when target is {
        Option.some(value: triple) => {
            if triple != host then {
                args.push("-target")
                args.push(triple)
            }
        }
        Option.none => { }
    }
    args.push("-std=c23")
    args.push("-O" + opt_level)
    args.push("-ffp-contract=off")
    if debug then {
        args.push("-g")
    }
    let user_flags = stage1_driver_split_words(cflags)
    let mutable flag_index = 0
    while flag_index < user_flags.length() {
        args.push(user_flags[flag_index])
        flag_index += 1
    }
    let mutable compile_index = 0
    while compile_index < c_compile_args.length() {
        args.push(c_compile_args[compile_index])
        compile_index += 1
    }
    if mode == "compile" then {
        args.push("-c")
    } else if mode == "asm" then {
        args.push("-S")
    }
    args.push(c_file)
    args.push("-o")
    args.push(out_file)
    let mutable link_index = 0
    while link_index < c_link_args.length() {
        args.push(c_link_args[link_index])
        link_index += 1
    }
    if mode == "link" then {
        if stage1_driver_target_is_windows(target) then {
            args.push("-lm")
            args.push("-lws2_32")
            args.push("-lbcrypt")
            args.push("-ladvapi32")
            args.push("-ldbghelp")
            args.push("-liphlpapi")
            args.push("-ldnsapi")
            args.push("-lcrypt32")
        } else {
            args.push("-lm")
            args.push("-lpthread")
        }
    }
    return Stage1DriverCompileArgv(program: program, arguments: args)
}

function stage1_driver_compile_argv_mode(cc: string, cflags: string, opt_level: string, debug: boolean, target: Option<string>, mode: string, c_file: string, out_file: string) -> Stage1DriverCompileArgv {
    let mutable no_compile_args: [string] = []
    let mutable no_link_args: [string] = []
    return stage1_driver_compile_argv_mode_passthrough(cc, cflags, opt_level, debug, target, mode, c_file, out_file, no_compile_args, no_link_args)
}

function stage1_driver_compile_argv_passthrough(cc: string, cflags: string, opt_level: string, debug: boolean, target: Option<string>, c_file: string, out_file: string, c_compile_args: [string], c_link_args: [string]) -> Stage1DriverCompileArgv {
    return stage1_driver_compile_argv_mode_passthrough(cc, cflags, opt_level, debug, target, "link", c_file, out_file, c_compile_args, c_link_args)
}

function stage1_driver_compile_argv(cc: string, cflags: string, opt_level: string, debug: boolean, target: Option<string>, c_file: string, out_file: string) -> Stage1DriverCompileArgv {
    return stage1_driver_compile_argv_mode(cc, cflags, opt_level, debug, target, "link", c_file, out_file)
}

function stage1_driver_opt_level_valid(value: string) -> boolean {
    return value == "0" or value == "1" or value == "2" or value == "3" or value == "s"
}

function stage1_driver_opt_level_error(value: string) -> string {
    return "invalid optimization level `" + value + "` (expected 0, 1, 2, 3, or s)"
}

function stage1_driver_emit_kind_valid(value: string) -> boolean {
    return value == "exe" or value == "c" or value == "xir"
}

function stage1_driver_message_format_error(value: string) -> string {
    return "unsupported message format `" + value + "` (expected json)"
}

// Mirrors x.ml add_include validation and deduplication for build/run/test.
function stage1_driver_include_dir_error(value: string) -> string {
    if value == "" then {
        return "option `-I` requires a non-empty directory"
    }
    if not filesystem.is_directory(value) then {
        return "include directory `" + value + "` does not exist or is not a directory"
    }
    return ""
}

function stage1_driver_include_add(dirs: [string], value: string) -> [string] {
    let mutable i = 0
    while i < dirs.length() {
        if dirs[i] == value then {
            return dirs
        }
        i += 1
    }
    let mutable out: [string] = []
    let mutable j = 0
    while j < dirs.length() {
        out.push(dirs[j])
        j += 1
    }
    out.push(value)
    return out
}

// ---- C compiler pass-through options (build/run) --------------------------
//
// Mirrors bin/x.ml `c_nonempty` / `c_existing_dir` / `parse_c_passthrough`
// and `parse_chdir`.  OCaml String.trim strips only ASCII space, tab, LF,
// form feed, and CR, so stage1_driver_is_trim_space matches that set.

function stage1_driver_ascii_trim_empty(value: string) -> boolean {
    let n = value.length()
    let mutable i = 0
    while i < n and stage1_driver_is_trim_space(value[i]) {
        i += 1
    }
    return i >= n
}

record Stage1DriverCPassStep {
    consumed: integer,
    error: string,
    compile_args: [string],
    link_args: [string],
}

function stage1_driver_cpass_none() -> Stage1DriverCPassStep {
    let mutable empty_compile: [string] = []
    let mutable empty_link: [string] = []
    return Stage1DriverCPassStep(consumed: 0, error: "", compile_args: empty_compile, link_args: empty_link)
}

function stage1_driver_cpass_fail(message: string) -> Stage1DriverCPassStep {
    let mutable empty_compile: [string] = []
    let mutable empty_link: [string] = []
    return Stage1DriverCPassStep(consumed: 0, error: message, compile_args: empty_compile, link_args: empty_link)
}

function stage1_driver_cpass_compile(consumed: integer, values: [string]) -> Stage1DriverCPassStep {
    let mutable empty_link: [string] = []
    return Stage1DriverCPassStep(consumed: consumed, error: "", compile_args: values, link_args: empty_link)
}

function stage1_driver_cpass_link(consumed: integer, values: [string]) -> Stage1DriverCPassStep {
    let mutable empty_compile: [string] = []
    return Stage1DriverCPassStep(consumed: consumed, error: "", compile_args: empty_compile, link_args: values)
}

// Mirrors x.ml `c_existing_dir`: the trim message differs from missing/non-dir.
function stage1_driver_cpass_dir_error(opt: string, kind: string, value: string) -> string {
    if stage1_driver_ascii_trim_empty(value) then {
        return "option `" + opt + "` requires a non-empty directory"
    }
    if not filesystem.is_directory(value) then {
        return kind + " directory `" + value + "` does not exist or is not a directory"
    }
    return ""
}

// Mirrors x.ml `c_existing_file`: Sys.file_exists && not (Sys.is_directory).
function stage1_driver_cpass_file_error(opt: string, kind: string, value: string) -> string {
    if stage1_driver_ascii_trim_empty(value) then {
        return "option `" + opt + "` requires a non-empty file"
    }
    if not filesystem.exists(value) or filesystem.is_directory(value) then {
        return kind + " file `" + value + "` does not exist or is not a file"
    }
    return ""
}

// Mirrors x.ml `forward_equals`: the value after `=` must be non-empty; the
// original token is forwarded verbatim.
function stage1_driver_cpass_forward_equals(token: string, opt: string) -> Stage1DriverCPassStep {
    let start = opt.length() + 1
    let value = token[from start until token.length()]
    if stage1_driver_ascii_trim_empty(value) then {
        return stage1_driver_cpass_fail("option `" + opt + "=<value>` requires a non-empty value")
    }
    let mutable values: [string] = []
    values.push(token)
    return stage1_driver_cpass_compile(1, values)
}

// Mirrors x.ml `c_bool_passthrough_flags` (forwarded verbatim).
function stage1_driver_cpass_is_bool_flag(token: string) -> boolean {
    return token == "-ffreestanding" or token == "-fno-builtin" or token == "-fcommon" or token == "-fno-common" or token == "-fomit-frame-pointer" or token == "-fstack-protector" or token == "-fstack-protector-strong" or token == "-fstack-protector-all" or token == "-fno-stack-protector" or token == "-nostdlibinc" or token == "-nobuiltininc" or token == "-ffunction-sections" or token == "-fdata-sections" or token == "-fno-plt" or token == "-pedantic" or token == "-Qunused-arguments"
}

// Consumes one C pass-through option at `args[index]`, mirroring the pattern
// order of compiler/bin/x.ml `parse_c_passthrough`.  `consumed` is 0 when the
// token is not a pass-through option, 1 for a single-token option, and 2 for
// an option with a separate value argument.
function stage1_driver_parse_c_passthrough_step(args: [string], index: integer) -> Stage1DriverCPassStep {
    if index < 0 or index >= args.length() then {
        return stage1_driver_cpass_none()
    }
    let token = args[index]
    if token == "-nostdinc" or token == "-pthread" or token == "-pipe" or token == "-w" then {
        let mutable values: [string] = []
        values.push(token)
        return stage1_driver_cpass_compile(1, values)
    }
    if token == "-D" or token == "-U" then {
        if index + 1 >= args.length() then {
            return stage1_driver_cpass_fail("option `" + token + "` requires a value")
        }
        let value = args[index + 1]
        if stage1_driver_ascii_trim_empty(value) then {
            return stage1_driver_cpass_fail("option `" + token + "` requires a non-empty macro")
        }
        let mutable values: [string] = []
        values.push(token)
        values.push(value)
        return stage1_driver_cpass_compile(2, values)
    }
    if token == "-isystem" then {
        if index + 1 >= args.length() then {
            return stage1_driver_cpass_fail("option `-isystem` requires a value")
        }
        let value = args[index + 1]
        if stage1_driver_ascii_trim_empty(value) then {
            return stage1_driver_cpass_fail("option `-isystem` requires a non-empty directory")
        }
        if not filesystem.is_directory(value) then {
            return stage1_driver_cpass_fail("system include directory `" + value + "` does not exist or is not a directory")
        }
        let mutable values: [string] = []
        values.push("-isystem")
        values.push(value)
        return stage1_driver_cpass_compile(2, values)
    }
    if token == "-include" then {
        if index + 1 >= args.length() then {
            return stage1_driver_cpass_fail("option `-include` requires a value")
        }
        let value = args[index + 1]
        let err = stage1_driver_cpass_file_error("-include", "include", value)
        if err != "" then {
            return stage1_driver_cpass_fail(err)
        }
        let mutable values: [string] = []
        values.push("-include")
        values.push(value)
        return stage1_driver_cpass_compile(2, values)
    }
    if token == "-imacros" then {
        if index + 1 >= args.length() then {
            return stage1_driver_cpass_fail("option `-imacros` requires a value")
        }
        let value = args[index + 1]
        let err = stage1_driver_cpass_file_error("-imacros", "macro include", value)
        if err != "" then {
            return stage1_driver_cpass_fail(err)
        }
        let mutable values: [string] = []
        values.push("-imacros")
        values.push(value)
        return stage1_driver_cpass_compile(2, values)
    }
    if token == "-iquote" then {
        if index + 1 >= args.length() then {
            return stage1_driver_cpass_fail("option `-iquote` requires a value")
        }
        let value = args[index + 1]
        let err = stage1_driver_cpass_dir_error("-iquote", "quote include", value)
        if err != "" then {
            return stage1_driver_cpass_fail(err)
        }
        let mutable values: [string] = []
        values.push("-iquote")
        values.push(value)
        return stage1_driver_cpass_compile(2, values)
    }
    if token == "-idirafter" then {
        if index + 1 >= args.length() then {
            return stage1_driver_cpass_fail("option `-idirafter` requires a value")
        }
        let value = args[index + 1]
        let err = stage1_driver_cpass_dir_error("-idirafter", "after include", value)
        if err != "" then {
            return stage1_driver_cpass_fail(err)
        }
        let mutable values: [string] = []
        values.push("-idirafter")
        values.push(value)
        return stage1_driver_cpass_compile(2, values)
    }
    if token == "-isystem-after" then {
        if index + 1 >= args.length() then {
            return stage1_driver_cpass_fail("option `-isystem-after` requires a value")
        }
        let value = args[index + 1]
        let err = stage1_driver_cpass_dir_error("-isystem-after", "system include after", value)
        if err != "" then {
            return stage1_driver_cpass_fail(err)
        }
        let mutable values: [string] = []
        values.push("-isystem-after")
        values.push(value)
        return stage1_driver_cpass_compile(2, values)
    }
    if token == "-isysroot" then {
        if index + 1 >= args.length() then {
            return stage1_driver_cpass_fail("option `-isysroot` requires a value")
        }
        let value = args[index + 1]
        let err = stage1_driver_cpass_dir_error("-isysroot", "sysroot", value)
        if err != "" then {
            return stage1_driver_cpass_fail(err)
        }
        let mutable values: [string] = []
        values.push("-isysroot")
        values.push(value)
        return stage1_driver_cpass_compile(2, values)
    }
    if token == "-march" then {
        return stage1_driver_cpass_fail("option `-march` requires a value (use -march=<value>)")
    }
    if strings.starts_with(token, "-march=") then {
        return stage1_driver_cpass_forward_equals(token, "-march")
    }
    if token == "-mtune" then {
        return stage1_driver_cpass_fail("option `-mtune` requires a value (use -mtune=<value>)")
    }
    if strings.starts_with(token, "-mtune=") then {
        return stage1_driver_cpass_forward_equals(token, "-mtune")
    }
    if token == "-mcpu" then {
        return stage1_driver_cpass_fail("option `-mcpu` requires a value (use -mcpu=<value>)")
    }
    if strings.starts_with(token, "-mcpu=") then {
        return stage1_driver_cpass_forward_equals(token, "-mcpu")
    }
    if token == "-fvisibility" then {
        return stage1_driver_cpass_fail("option `-fvisibility` requires a value (use -fvisibility=<value>)")
    }
    if strings.starts_with(token, "-fvisibility=") then {
        return stage1_driver_cpass_forward_equals(token, "-fvisibility")
    }
    if stage1_driver_cpass_is_bool_flag(token) then {
        let mutable values: [string] = []
        values.push(token)
        return stage1_driver_cpass_compile(1, values)
    }
    if token == "-L" then {
        if index + 1 >= args.length() then {
            return stage1_driver_cpass_fail("option `-L` requires a value")
        }
        let value = args[index + 1]
        if stage1_driver_ascii_trim_empty(value) then {
            return stage1_driver_cpass_fail("option `-L` requires a non-empty directory")
        }
        if not filesystem.is_directory(value) then {
            return stage1_driver_cpass_fail("library directory `" + value + "` does not exist or is not a directory")
        }
        let mutable values: [string] = []
        values.push("-L")
        values.push(value)
        return stage1_driver_cpass_link(2, values)
    }
    if token == "-Xlinker" then {
        if index + 1 >= args.length() then {
            return stage1_driver_cpass_fail("option `-Xlinker` requires a value")
        }
        let value = args[index + 1]
        if stage1_driver_ascii_trim_empty(value) then {
            return stage1_driver_cpass_fail("option `-Xlinker` requires a non-empty argument")
        }
        let mutable values: [string] = []
        values.push("-Xlinker")
        values.push(value)
        return stage1_driver_cpass_link(2, values)
    }
    if token.length() > 2 and strings.starts_with(token, "-D") then {
        let value = token[from 2 until token.length()]
        if stage1_driver_ascii_trim_empty(value) then {
            return stage1_driver_cpass_fail("option `-D` requires a non-empty macro")
        }
        let mutable values: [string] = []
        values.push("-D")
        values.push(value)
        return stage1_driver_cpass_compile(1, values)
    }
    if token.length() > 2 and strings.starts_with(token, "-U") then {
        let value = token[from 2 until token.length()]
        if stage1_driver_ascii_trim_empty(value) then {
            return stage1_driver_cpass_fail("option `-U` requires a non-empty macro")
        }
        let mutable values: [string] = []
        values.push("-U")
        values.push(value)
        return stage1_driver_cpass_compile(1, values)
    }
    if token.length() > 2 and strings.starts_with(token, "-L") then {
        let value = token[from 2 until token.length()]
        if stage1_driver_ascii_trim_empty(value) then {
            return stage1_driver_cpass_fail("option `-L` requires a non-empty directory")
        }
        if not filesystem.is_directory(value) then {
            return stage1_driver_cpass_fail("library directory `" + value + "` does not exist or is not a directory")
        }
        let mutable values: [string] = []
        values.push("-L")
        values.push(value)
        return stage1_driver_cpass_link(1, values)
    }
    if strings.starts_with(token, "-Wl,") then {
        let payload = token[from 4 until token.length()]
        if stage1_driver_ascii_trim_empty(payload) then {
            return stage1_driver_cpass_fail("option `-Wl,<arg>` requires a non-empty argument")
        }
        let mutable values: [string] = []
        values.push(token)
        return stage1_driver_cpass_link(1, values)
    }
    if strings.starts_with(token, "-Wa,") then {
        let payload = token[from 4 until token.length()]
        if stage1_driver_ascii_trim_empty(payload) then {
            return stage1_driver_cpass_fail("option `-Wa,<arg>` requires a non-empty argument")
        }
        let mutable values: [string] = []
        values.push(token)
        return stage1_driver_cpass_compile(1, values)
    }
    if strings.starts_with(token, "-Wp,") then {
        let payload = token[from 4 until token.length()]
        if stage1_driver_ascii_trim_empty(payload) then {
            return stage1_driver_cpass_fail("option `-Wp,<arg>` requires a non-empty argument")
        }
        let mutable values: [string] = []
        values.push(token)
        return stage1_driver_cpass_compile(1, values)
    }
    return stage1_driver_cpass_none()
}

record Stage1DriverChdirStep {
    consumed: integer,
    error: string,
}

// Mirrors bin/x.ml `parse_chdir`: `-C <dir>` is accepted only as the first
// command argument (global -v/-q/--color may precede it) and changes the
// process working directory immediately, before later options and paths are
// resolved.
function stage1_driver_parse_chdir_step(args: [string], index: integer, chdir_used: boolean, seen_command_arg: boolean) -> Stage1DriverChdirStep {
    if index < 0 or index >= args.length() or args[index] != "-C" then {
        return Stage1DriverChdirStep(consumed: 0, error: "")
    }
    if index + 1 >= args.length() then {
        return Stage1DriverChdirStep(consumed: 0, error: "option `-C` requires a value")
    }
    let value = args[index + 1]
    if chdir_used then {
        return Stage1DriverChdirStep(consumed: 0, error: "option `-C` may only be specified once")
    }
    if seen_command_arg then {
        return Stage1DriverChdirStep(consumed: 0, error: "option `-C` must be the first option")
    }
    if stage1_driver_ascii_trim_empty(value) then {
        return Stage1DriverChdirStep(consumed: 0, error: "option `-C` requires a non-empty directory")
    }
    if not filesystem.is_directory(value) then {
        return Stage1DriverChdirStep(consumed: 0, error: "working directory `" + value + "` does not exist or is not a directory")
    }
    when os.change_directory(value) is {
        Result.ok(value: _) => {
            return Stage1DriverChdirStep(consumed: 2, error: "")
        }
        Result.error(problem: e) => {
            return Stage1DriverChdirStep(consumed: 0, error: "cannot change directory to `" + value + "`: " + e.message)
        }
    }
    return Stage1DriverChdirStep(consumed: 0, error: "")
}

constant STAGE1_DRIVER_FORCE_REBUILD_ENV = "X_FORCE_REBUILD"
constant STAGE1_DRIVER_JOBS_OVERRIDE_ENV = "X_JOBS_EXPLICIT"

// Propagates explicit CLI options parsed from the arguments into the process
// environment variables consumed by the FTLC scheduler and cache layer:
// `X_JOBS_EXPLICIT` strictly overrides `X_JOBS`, and `X_FORCE_REBUILD=1`
// records `-a` (force rebuild).  A parse without `--jobs`/`-a` clears the
// override so repeated parser calls in one process never leak stale state.
function stage1_driver_sync_cli_overrides(jobs: integer, force_rebuild: boolean) {
    if jobs > 0 then {
        when os.set_environment(STAGE1_DRIVER_JOBS_OVERRIDE_ENV, string(jobs)) is {
            Result.ok(value: _) => { }
            Result.error(problem: _) => { }
        }
    } else {
        when os.remove_environment(STAGE1_DRIVER_JOBS_OVERRIDE_ENV) is {
            Result.ok(value: _) => { }
            Result.error(problem: _) => { }
        }
    }
    if force_rebuild then {
        when os.set_environment(STAGE1_DRIVER_FORCE_REBUILD_ENV, "1") is {
            Result.ok(value: _) => { }
            Result.error(problem: _) => { }
        }
    } else {
        when os.remove_environment(STAGE1_DRIVER_FORCE_REBUILD_ENV) is {
            Result.ok(value: _) => { }
            Result.error(problem: _) => { }
        }
    }
}

record Stage1DriverBuildArgs {
    input: string,
    has_input: boolean,
    output: string,
    has_output: boolean,
    emit_kind: string,
    emit_c: string,
    has_emit_c: boolean,
    emit_xir: string,
    has_emit_xir: boolean,
    cc: string,
    cflags: string,
    opt: string,
    debug: boolean,
    target: Option<string>,
    json: boolean,
    verbose: boolean,
    mode: string,
    dry_run: boolean,
    xflag: boolean,
    includes: [string],
    c_compile_args: [string],
    c_link_args: [string],
    pipeline: string,
    profile: string,
    facts: string,
    has_facts: boolean,
    cache: boolean,
    no_cache: boolean,
    jobs: integer,
    force_rebuild: boolean,
    release: boolean,
    help: boolean,
    error: string,
}

// Mirrors compiler/bin/x.ml handle_build option parsing.
function stage1_driver_parse_build_args(args: [string]) -> Stage1DriverBuildArgs {
    let mutable input = ""
    let mutable has_input = false
    let mutable output = ""
    let mutable has_output = false
    let mutable emit_kind = "exe"
    let mutable emit_c = ""
    let mutable has_emit_c = false
    let mutable emit_xir = ""
    let mutable has_emit_xir = false
    let mutable cc = stage1_driver_env_cc()
    let mutable cflags = stage1_driver_env_raw("X_CFLAGS")
    let mutable opt = "3"
    let mutable debug = false
    let mutable target_value = ""
    let mutable has_target = false
    let mutable json = false
    let mutable verbose = false
    let mutable mode = "link"
    let mutable dry_run = false
    let mutable xflag = false
    let mutable includes: [string] = []
    let mutable c_compile_args: [string] = []
    let mutable c_link_args: [string] = []
    let mutable pipeline = "legacy"
    let mutable profile = ""
    let mutable facts = ""
    let mutable has_facts = false
    let mutable cache = false
    let mutable no_cache = false
    let mutable jobs = 0
    let mutable force_rebuild = false
    let mutable release = false
    let mutable chdir_used = false
    let mutable seen_command_arg = false
    let mutable help = false
    let mutable error = ""
    let mutable i = 0
    while i < args.length() and error == "" and not help {
        let step = stage1_driver_cli_global_step(args, i)
        if step.error != "" then {
            error = step.error
        } else if step.consumed > 0 then {
            if step.verbose then {
                verbose = true
            }
            i += step.consumed
        } else {
            let chdir_step = stage1_driver_parse_chdir_step(args, i, chdir_used, seen_command_arg)
            if chdir_step.error != "" then {
                error = chdir_step.error
                continue
            }
            if chdir_step.consumed > 0 then {
                chdir_used = true
                seen_command_arg = true
                i += chdir_step.consumed
                continue
            }
            seen_command_arg = true
            let pass_step = stage1_driver_parse_c_passthrough_step(args, i)
            if pass_step.error != "" then {
                error = pass_step.error
                continue
            }
            if pass_step.consumed > 0 then {
                let mutable pidx = 0
                while pidx < pass_step.compile_args.length() {
                    c_compile_args.push(pass_step.compile_args[pidx])
                    pidx += 1
                }
                let mutable lidx = 0
                while lidx < pass_step.link_args.length() {
                    c_link_args.push(pass_step.link_args[lidx])
                    lidx += 1
                }
                i += pass_step.consumed
                continue
            }
            let token = args[i]
            if token == "--help" or token == "-h" then {
                help = true
            } else if token == "-o" then {
                if i + 1 >= args.length() then {
                    error = "option `-o` requires a value"
                } else {
                    output = args[i + 1]
                    has_output = true
                    i += 2
                }
            } else if token == "-c" or token == "--compile-only" then {
                if mode == "asm" then {
                    error = "cannot combine -c/--compile-only with -S/--emit-asm"
                } else {
                    mode = "compile"
                    i += 1
                }
            } else if token == "-S" or token == "--emit-asm" then {
                if mode == "compile" then {
                    error = "cannot combine -c/--compile-only with -S/--emit-asm"
                } else {
                    mode = "asm"
                    i += 1
                }
            } else if token == "-n" or token == "--dry-run" then {
                dry_run = true
                i += 1
            } else if token == "-x" then {
                xflag = true
                i += 1
            } else if token == "-a" then {
                force_rebuild = true
                i += 1
            } else if token == "--cache" then {
                cache = true
                i += 1
            } else if token == "--no-cache" then {
                no_cache = true
                i += 1
            } else if token == "--pipeline" then {
                if i + 1 >= args.length() then {
                    error = "option `--pipeline` requires a value"
                } else {
                    when stage1_driver_pipeline_resolve(args[i + 1]) is {
                        Result.ok(value: _resolved) => {
                            pipeline = args[i + 1]
                            i += 2
                        }
                        Result.error(problem: message) => {
                            error = message
                        }
                    }
                }
            } else if strings.starts_with(token, "--pipeline=") then {
                when strings.cut_prefix(token, "--pipeline=") is {
                    Option.some(value: value) => {
                        when stage1_driver_pipeline_resolve(value) is {
                            Result.ok(value: _resolved) => {
                                pipeline = value
                                i += 1
                            }
                            Result.error(problem: message) => {
                                error = message
                            }
                        }
                    }
                    Option.none => {
                        error = "unknown option `" + token + "`"
                    }
                }
            } else if token == "--facts" then {
                if i + 1 >= args.length() then {
                    error = "option `--facts` requires a value"
                } else {
                    facts = args[i + 1]
                    has_facts = true
                    i += 2
                }
            } else if strings.starts_with(token, "--facts=") then {
                when strings.cut_prefix(token, "--facts=") is {
                    Option.some(value: value) => {
                        facts = value
                        has_facts = true
                        i += 1
                    }
                    Option.none => {
                        error = "unknown option `" + token + "`"
                    }
                }
            } else if token == "-j" or token == "--jobs" then {
                if i + 1 >= args.length() then {
                    error = "option `-j`/`--jobs` requires a value"
                } else {
                    when stage1_driver_parse_positive_int(args[i + 1]) is {
                        Option.some(value: n) => {
                            jobs = n
                            i += 2
                        }
                        Option.none => {
                            error = "invalid job count `" + args[i + 1] + "` (expected a positive integer)"
                        }
                    }
                }
            } else if strings.starts_with(token, "--jobs=") then {
                when strings.cut_prefix(token, "--jobs=") is {
                    Option.some(value: value) => {
                        when stage1_driver_parse_positive_int(value) is {
                            Option.some(value: n) => {
                                jobs = n
                                i += 1
                            }
                            Option.none => {
                                error = "invalid job count `" + value + "` (expected a positive integer)"
                            }
                        }
                    }
                    Option.none => {
                        error = "unknown option `" + token + "`"
                    }
                }
            } else if token == "-I" then {
                if i + 1 >= args.length() then {
                    error = "option `-I` requires a value"
                } else {
                    let value = args[i + 1]
                    let dir_error = stage1_driver_include_dir_error(value)
                    if dir_error != "" then {
                        error = dir_error
                    } else {
                        includes = stage1_driver_include_add(includes, value)
                        i += 2
                    }
                }
            } else if token.length() > 2 and strings.starts_with(token, "-I") then {
                when strings.cut_prefix(token, "-I") is {
                    Option.some(value: value) => {
                        let dir_error = stage1_driver_include_dir_error(value)
                        if dir_error != "" then {
                            error = dir_error
                        } else {
                            includes = stage1_driver_include_add(includes, value)
                            i += 1
                        }
                    }
                    Option.none => {
                        error = "unknown option `" + token + "`"
                    }
                }
            } else if token == "--emit" then {
                if i + 1 >= args.length() then {
                    error = "option `--emit` requires a value"
                } else {
                    let value = args[i + 1]
                    if stage1_driver_emit_kind_valid(value) then {
                        emit_kind = value
                        i += 2
                    } else {
                        error = "invalid --emit value `" + value + "` (expected c, xir, or exe)"
                    }
                }
            } else if token == "--emit-c" then {
                if i + 1 >= args.length() then {
                    error = "option `--emit-c` requires a value"
                } else {
                    emit_c = args[i + 1]
                    has_emit_c = true
                    i += 2
                }
            } else if token == "--emit-xir" then {
                if i + 1 >= args.length() then {
                    error = "option `--emit-xir` requires a value"
                } else {
                    emit_xir = args[i + 1]
                    has_emit_xir = true
                    i += 2
                }
            } else if token == "--cc" then {
                if i + 1 >= args.length() then {
                    error = "option `--cc` requires a value"
                } else {
                    cc = args[i + 1]
                    i += 2
                }
            } else if token == "--cflags" then {
                if i + 1 >= args.length() then {
                    error = "option `--cflags` requires a value"
                } else {
                    cflags = args[i + 1]
                    i += 2
                }
            } else if token == "-O" or token == "--opt" then {
                if i + 1 >= args.length() then {
                    error = "option `-O`/`--opt` requires a value"
                } else {
                    let value = args[i + 1]
                    if stage1_driver_opt_level_valid(value) then {
                        opt = value
                        i += 2
                    } else {
                        error = stage1_driver_opt_level_error(value)
                    }
                }
            } else if token.length() > 2 and strings.starts_with(token, "-O") then {
                when strings.cut_prefix(token, "-O") is {
                    Option.some(value: value) => {
                        if stage1_driver_opt_level_valid(value) then {
                            opt = value
                            i += 1
                        } else {
                            error = stage1_driver_opt_level_error(value)
                        }
                    }
                    Option.none => {
                        error = "unknown option `" + token + "`"
                    }
                }
            } else if strings.starts_with(token, "--opt=") then {
                when strings.cut_prefix(token, "--opt=") is {
                    Option.some(value: value) => {
                        if stage1_driver_opt_level_valid(value) then {
                            opt = value
                            i += 1
                        } else {
                            error = stage1_driver_opt_level_error(value)
                        }
                    }
                    Option.none => {
                        error = "unknown option `" + token + "`"
                    }
                }
            } else if token == "-g" then {
                debug = true
                i += 1
            } else if token == "--debug" then {
                debug = true
                profile = "debug"
                i += 1
            } else if token == "--release" then {
                opt = "3"
                release = true
                profile = "release"
                i += 1
            } else if token == "--target" then {
                if i + 1 >= args.length() then {
                    error = "option `--target` requires a value"
                } else {
                    let value = args[i + 1]
                    when stage1_driver_resolve_target(value) is {
                        Result.ok(value: resolved) => {
                            target_value = resolved
                            has_target = true
                            i += 2
                        }
                        Result.error(problem: bad) => {
                            error = "unsupported target `" + bad + "`"
                        }
                    }
                }
            } else if token == "--json" then {
                json = true
                i += 1
            } else if token == "--message-format" then {
                if i + 1 >= args.length() then {
                    error = "option `--message-format` requires a value"
                } else {
                    let value = args[i + 1]
                    if value == "json" then {
                        json = true
                        i += 2
                    } else {
                        error = stage1_driver_message_format_error(value)
                    }
                }
            } else if token == "--message-format=json" then {
                json = true
                i += 1
            } else if strings.starts_with(token, "--message-format=") then {
                when strings.cut_prefix(token, "--message-format=") is {
                    Option.some(value: value) => {
                        if value == "json" then {
                            json = true
                            i += 1
                        } else {
                            error = stage1_driver_message_format_error(value)
                        }
                    }
                    Option.none => {
                        error = "unknown option `" + token + "`"
                    }
                }
            } else if stage1_driver_cli_is_option(token) then {
                error = "unknown option `" + token + "`"
            } else if not has_input then {
                input = token
                has_input = true
                i += 1
            } else {
                error = "unexpected argument `" + token + "`"
            }
        }
    }
    let mutable target_opt: Option<string> = Option.none
    if has_target then {
        target_opt = Option.some(value: target_value)
    }
    stage1_driver_sync_cli_overrides(jobs, force_rebuild)
    return Stage1DriverBuildArgs(
        input: input,
        has_input: has_input,
        output: output,
        has_output: has_output,
        emit_kind: emit_kind,
        emit_c: emit_c,
        has_emit_c: has_emit_c,
        emit_xir: emit_xir,
        has_emit_xir: has_emit_xir,
        cc: cc,
        cflags: cflags,
        opt: opt,
        debug: debug,
        target: target_opt,
        json: json,
        verbose: verbose,
        mode: mode,
        dry_run: dry_run,
        xflag: xflag,
        includes: includes,
        c_compile_args: c_compile_args,
        c_link_args: c_link_args,
        pipeline: pipeline,
        profile: profile,
        facts: facts,
        has_facts: has_facts,
        cache: cache,
        no_cache: no_cache,
        jobs: jobs,
        force_rebuild: force_rebuild,
        release: release,
        help: help,
        error: error)
}

record Stage1DriverRunArgs {
    input: string,
    has_input: boolean,
    extra: [string],
    cc: string,
    cflags: string,
    opt: string,
    debug: boolean,
    verbose: boolean,
    xflag: boolean,
    includes: [string],
    c_compile_args: [string],
    c_link_args: [string],
    pipeline: string,
    profile: string,
    facts: string,
    has_facts: boolean,
    cache: boolean,
    no_cache: boolean,
    jobs: integer,
    force_rebuild: boolean,
    release: boolean,
    help: boolean,
    error: string,
}

// Mirrors compiler/bin/x.ml handle_run option parsing, including `--` and the
// legacy form where bare arguments after the source file are passed to the
// program.
function stage1_driver_parse_run_args(args: [string]) -> Stage1DriverRunArgs {
    let mutable input = ""
    let mutable has_input = false
    let mutable extra: [string] = []
    let mutable cc = stage1_driver_env_cc()
    let mutable cflags = stage1_driver_env_raw("X_CFLAGS")
    let mutable opt = "3"
    let mutable debug = false
    let mutable verbose = false
    let mutable xflag = false
    let mutable includes: [string] = []
    let mutable c_compile_args: [string] = []
    let mutable c_link_args: [string] = []
    let mutable pipeline = "legacy"
    let mutable profile = ""
    let mutable facts = ""
    let mutable has_facts = false
    let mutable cache = false
    let mutable no_cache = false
    let mutable jobs = 0
    let mutable force_rebuild = false
    let mutable release = false
    let mutable chdir_used = false
    let mutable seen_command_arg = false
    let mutable help = false
    let mutable error = ""
    let mutable i = 0
    let mutable running = true
    while i < args.length() and error == "" and not help and running {
        let step = stage1_driver_cli_global_step(args, i)
        if step.error != "" then {
            error = step.error
        } else if step.consumed > 0 then {
            if step.verbose then {
                verbose = true
            }
            i += step.consumed
        } else {
            let chdir_step = stage1_driver_parse_chdir_step(args, i, chdir_used, seen_command_arg)
            if chdir_step.error != "" then {
                error = chdir_step.error
                continue
            }
            if chdir_step.consumed > 0 then {
                chdir_used = true
                seen_command_arg = true
                i += chdir_step.consumed
                continue
            }
            seen_command_arg = true
            let pass_step = stage1_driver_parse_c_passthrough_step(args, i)
            if pass_step.error != "" then {
                error = pass_step.error
                continue
            }
            if pass_step.consumed > 0 then {
                let mutable pidx = 0
                while pidx < pass_step.compile_args.length() {
                    c_compile_args.push(pass_step.compile_args[pidx])
                    pidx += 1
                }
                let mutable lidx = 0
                while lidx < pass_step.link_args.length() {
                    c_link_args.push(pass_step.link_args[lidx])
                    lidx += 1
                }
                i += pass_step.consumed
                continue
            }
            let token = args[i]
            if token == "--" then {
                let mutable j = i + 1
                while j < args.length() {
                    extra.push(args[j])
                    j += 1
                }
                running = false
            } else if token == "--help" or token == "-h" then {
                help = true
            } else if token == "-x" then {
                xflag = true
                i += 1
            } else if token == "--cache" then {
                cache = true
                i += 1
            } else if token == "--no-cache" then {
                no_cache = true
                i += 1
            } else if token == "--pipeline" then {
                if i + 1 >= args.length() then {
                    error = "option `--pipeline` requires a value"
                } else {
                    when stage1_driver_pipeline_resolve(args[i + 1]) is {
                        Result.ok(value: _resolved) => {
                            pipeline = args[i + 1]
                            i += 2
                        }
                        Result.error(problem: message) => {
                            error = message
                        }
                    }
                }
            } else if strings.starts_with(token, "--pipeline=") then {
                when strings.cut_prefix(token, "--pipeline=") is {
                    Option.some(value: value) => {
                        when stage1_driver_pipeline_resolve(value) is {
                            Result.ok(value: _resolved) => {
                                pipeline = value
                                i += 1
                            }
                            Result.error(problem: message) => {
                                error = message
                            }
                        }
                    }
                    Option.none => {
                        error = "unknown option `" + token + "`"
                    }
                }
            } else if token == "--facts" then {
                if i + 1 >= args.length() then {
                    error = "option `--facts` requires a value"
                } else {
                    facts = args[i + 1]
                    has_facts = true
                    i += 2
                }
            } else if strings.starts_with(token, "--facts=") then {
                when strings.cut_prefix(token, "--facts=") is {
                    Option.some(value: value) => {
                        facts = value
                        has_facts = true
                        i += 1
                    }
                    Option.none => {
                        error = "unknown option `" + token + "`"
                    }
                }
            } else if token == "-j" or token == "--jobs" then {
                if i + 1 >= args.length() then {
                    error = "option `-j`/`--jobs` requires a value"
                } else {
                    when stage1_driver_parse_positive_int(args[i + 1]) is {
                        Option.some(value: n) => {
                            jobs = n
                            i += 2
                        }
                        Option.none => {
                            error = "invalid job count `" + args[i + 1] + "` (expected a positive integer)"
                        }
                    }
                }
            } else if strings.starts_with(token, "--jobs=") then {
                when strings.cut_prefix(token, "--jobs=") is {
                    Option.some(value: value) => {
                        when stage1_driver_parse_positive_int(value) is {
                            Option.some(value: n) => {
                                jobs = n
                                i += 1
                            }
                            Option.none => {
                                error = "invalid job count `" + value + "` (expected a positive integer)"
                            }
                        }
                    }
                    Option.none => {
                        error = "unknown option `" + token + "`"
                    }
                }
            } else if token == "-I" then {
                if i + 1 >= args.length() then {
                    error = "option `-I` requires a value"
                } else {
                    let value = args[i + 1]
                    let dir_error = stage1_driver_include_dir_error(value)
                    if dir_error != "" then {
                        error = dir_error
                    } else {
                        includes = stage1_driver_include_add(includes, value)
                        i += 2
                    }
                }
            } else if token.length() > 2 and strings.starts_with(token, "-I") then {
                when strings.cut_prefix(token, "-I") is {
                    Option.some(value: value) => {
                        let dir_error = stage1_driver_include_dir_error(value)
                        if dir_error != "" then {
                            error = dir_error
                        } else {
                            includes = stage1_driver_include_add(includes, value)
                            i += 1
                        }
                    }
                    Option.none => {
                        error = "unknown option `" + token + "`"
                    }
                }
            } else if token == "--cc" then {
                if i + 1 >= args.length() then {
                    error = "option `--cc` requires a value"
                } else {
                    cc = args[i + 1]
                    i += 2
                }
            } else if token == "--cflags" then {
                if i + 1 >= args.length() then {
                    error = "option `--cflags` requires a value"
                } else {
                    cflags = args[i + 1]
                    i += 2
                }
            } else if token == "-O" or token == "--opt" then {
                if i + 1 >= args.length() then {
                    error = "option `-O`/`--opt` requires a value"
                } else {
                    let value = args[i + 1]
                    if stage1_driver_opt_level_valid(value) then {
                        opt = value
                        i += 2
                    } else {
                        error = stage1_driver_opt_level_error(value)
                    }
                }
            } else if token.length() > 2 and strings.starts_with(token, "-O") then {
                when strings.cut_prefix(token, "-O") is {
                    Option.some(value: value) => {
                        if stage1_driver_opt_level_valid(value) then {
                            opt = value
                            i += 1
                        } else {
                            error = stage1_driver_opt_level_error(value)
                        }
                    }
                    Option.none => {
                        error = "unknown option `" + token + "`"
                    }
                }
            } else if strings.starts_with(token, "--opt=") then {
                when strings.cut_prefix(token, "--opt=") is {
                    Option.some(value: value) => {
                        if stage1_driver_opt_level_valid(value) then {
                            opt = value
                            i += 1
                        } else {
                            error = stage1_driver_opt_level_error(value)
                        }
                    }
                    Option.none => {
                        error = "unknown option `" + token + "`"
                    }
                }
            } else if token == "-a" then {
                force_rebuild = true
                i += 1
            } else if token == "-g" then {
                debug = true
                i += 1
            } else if token == "--debug" then {
                debug = true
                profile = "debug"
                i += 1
            } else if token == "--release" then {
                opt = "3"
                release = true
                profile = "release"
                i += 1
            } else if stage1_driver_cli_is_option(token) then {
                error = "unknown option `" + token + "`"
            } else if not has_input then {
                input = token
                has_input = true
                i += 1
            } else {
                let mutable j = i
                while j < args.length() {
                    extra.push(args[j])
                    j += 1
                }
                running = false
            }
        }
    }
    stage1_driver_sync_cli_overrides(jobs, force_rebuild)
    return Stage1DriverRunArgs(
        input: input,
        has_input: has_input,
        extra: extra,
        cc: cc,
        cflags: cflags,
        opt: opt,
        debug: debug,
        verbose: verbose,
        xflag: xflag,
        includes: includes,
        c_compile_args: c_compile_args,
        c_link_args: c_link_args,
        pipeline: pipeline,
        profile: profile,
        facts: facts,
        has_facts: has_facts,
        cache: cache,
        no_cache: no_cache,
        jobs: jobs,
        force_rebuild: force_rebuild,
        release: release,
        help: help,
        error: error)
}

function stage1_driver_mod_default_module_name(dir: string) -> string {
    return stage1_driver_mod_default_module_name_at(dir, stage1_driver_env_current_directory())
}

// ---- output path resolution (bin/x.ml resolve_output / ensure_dir) -----

function stage1_driver_ends_with_sep(path_text: string) -> boolean {
    let n = path_text.length()
    return n > 0 and (path_text[n - 1] == '/' or path_text[n - 1] == '\\')
}

function stage1_driver_join_dir(dir: string, name: string) -> string {
    if dir == "" then {
        return name
    }
    if stage1_driver_ends_with_sep(dir) then {
        return dir + name
    }
    return path.join([dir, name])
}

function stage1_driver_ensure_dir(dir: string) -> Result<unit, string> {
    if dir == "" or dir == "." or filesystem.is_directory(dir) then {
        return Result.ok(value: ())
    }
    if filesystem.exists(dir) then {
        return Result.error(problem: "output path `" + dir + "` is not a directory")
    }
    let parent = path.directory_name(dir)
    if parent != dir then {
        when stage1_driver_ensure_dir(parent) is {
            Result.ok(value: _) => { }
            Result.error(problem: message) => {
                return Result.error(problem: message)
            }
        }
    }
    when filesystem.create_directory(dir) is {
        Result.ok(value: _) => {
            return Result.ok(value: ())
        }
        Result.error(problem: e) => {
            if filesystem.is_directory(dir) then {
                return Result.ok(value: ())
            }
            return Result.error(problem:
                "cannot create output directory `" + dir + "`: " + e.message)
        }
    }
    return Result.error(problem: "unreachable")
}

function stage1_driver_resolve_output_create(create: boolean, out: Option<string>, base: string, ext: string) -> Result<string, string> {
    when out is {
        Option.none => {
            return Result.ok(value: base + ext)
        }
        Option.some(value: raw) => {
            if raw == "" then {
                return Result.error(problem: "empty output path")
            }
            if stage1_driver_ends_with_sep(raw) or filesystem.is_directory(raw) then {
                let dir = stage1_driver_strip_trailing_seps(raw)
                if create then {
                    when stage1_driver_ensure_dir(dir) is {
                        Result.ok(value: _) => { }
                        Result.error(problem: message) => {
                            return Result.error(problem: message)
                        }
                    }
                }
                return Result.ok(value: stage1_driver_join_dir(dir, base + ext))
            }
            return Result.ok(value: raw)
        }
    }
    return Result.error(problem: "unreachable")
}

function stage1_driver_resolve_output(out: Option<string>, base: string, ext: string) -> Result<string, string> {
    return stage1_driver_resolve_output_create(true, out, base, ext)
}

function stage1_driver_actual_executable(out: string) -> string {
    if os.is_windows() and not strings.ends_with(out, ".exe") then {
        return out + ".exe"
    }
    return out
}

// Mirrors bin/x.ml source_base: basename without its final `.ext` component.
function stage1_driver_source_base(file: string) -> string {
    let base = path.base_name(file)
    when strings.last_index_char(base, '.') is {
        Option.some(value: index) => {
            return base[from 0 until index]
        }
        Option.none => { }
    }
    return base
}

function stage1_driver_output_arg(has_output: boolean, output: string) -> Option<string> {
    if has_output then {
        return Option.some(value: output)
    }
    return Option.none
}

// ---- package pattern expansion (xcli_pkg.ml + xcli_work.ml subset) ------

function stage1_driver_pkg_has_ellipsis(value: string) -> boolean {
    let n = value.length()
    let mutable i = 0
    while i + 2 < n {
        if value[i] == '.' and value[i + 1] == '.' and value[i + 2] == '.' then {
            return true
        }
        i += 1
    }
    return false
}

function stage1_driver_pkg_is_pattern_arg(arg: string) -> boolean {
    if stage1_driver_pkg_has_ellipsis(arg) then {
        return true
    }
    if arg == "." then {
        return true
    }
    if filesystem.is_directory(arg) then {
        return true
    }
    let n = arg.length()
    if n > 0 and (arg[n - 1] == '/' or arg[n - 1] == '\\') then {
        return true
    }
    return false
}

function stage1_driver_pkg_is_test_file(path_text: string) -> boolean {
    return strings.ends_with(stage1_driver_posix_basename(path_text), "_test.x")
}

function stage1_driver_pkg_split_components(value: string) -> [string] {
    let parts = strings.split(value, "/")
    let mutable out: [string] = []
    let mutable i = 0
    while i < parts.length() {
        if parts[i] != "" and parts[i] != "." then {
            out.push(parts[i])
        }
        i += 1
    }
    return out
}

function stage1_driver_pkg_split_root(value: string) -> (string, [string]) {
    let length = value.length()
    if length >= 2 and value[1] == ':' then {
        let root = strings.to_ascii_lower(value[from 0 until 2]) + "/"
        let rest = value[from 2 until length]
        return (root, stage1_driver_pkg_split_components(rest))
    }
    if length > 0 and value[0] == '/' then {
        return ("/", stage1_driver_pkg_split_components(value))
    }
    return ("", stage1_driver_pkg_split_components(value))
}

function stage1_driver_pkg_component_eq(left: string, right: string) -> boolean {
    if os.is_windows() then {
        return strings.to_ascii_lower(left) == strings.to_ascii_lower(right)
    }
    return left == right
}

function stage1_driver_pkg_relpath(from_path: string, to_path: string) -> string {
    let f = stage1_driver_collapse_path(stage1_driver_normalize_slashes(from_path))
    let t = stage1_driver_collapse_path(stage1_driver_normalize_slashes(to_path))
    let (root_from, comps_from) = stage1_driver_pkg_split_root(f)
    let (root_to, comps_to) = stage1_driver_pkg_split_root(t)
    if root_from != root_to then {
        return t
    }
    let mutable common = 0
    let mutable limit = comps_from.length()
    if comps_to.length() < limit then {
        limit = comps_to.length()
    }
    while common < limit and stage1_driver_pkg_component_eq(comps_from[common], comps_to[common]) {
        common += 1
    }
    let mutable out = new_string_builder()
    let mutable first = true
    let mutable ups = comps_from.length() - common
    while ups > 0 {
        if not first then {
            out.append("/")
        }
        out.append("..")
        first = false
        ups -= 1
    }
    let mutable j = common
    while j < comps_to.length() {
        if not first then {
            out.append("/")
        }
        out.append(comps_to[j])
        first = false
        j += 1
    }
    let result = out.to_string()
    if result == "" then {
        return "."
    }
    return result
}

function stage1_driver_pkg_skip_dir_name(name: string) -> boolean {
    if name == "_build" or name == ".xcache" or name == ".git" then {
        return true
    }
    if name.length() > 0 and (name[0] == '.' or name[0] == '_') then {
        return true
    }
    return false
}

function stage1_driver_pkg_walk_x(full: string, rel: string, mutable acc: [string]) {
    let mutable names: [string] = []
    when filesystem.list_directory(full) is {
        Result.ok(value: entries) => {
            let mutable i = 0
            while i < entries.length() {
                names.push(entries[i].name)
                i += 1
            }
            filesystem.sort_strings(names)
        }
        Result.error(problem: _e) => { }
    }
    let mutable j = 0
    while j < names.length() {
        let entry = names[j]
        let child = stage1_driver_join_posix(full, entry)
        let mutable rel_path = entry
        if rel != "" then {
            rel_path = rel + "/" + entry
        }
        if filesystem.is_directory(child) then {
            if not stage1_driver_pkg_skip_dir_name(entry) then {
                stage1_driver_pkg_walk_x(child, rel_path, acc)
            }
        } else if strings.ends_with(entry, ".x") then {
            acc.push(rel_path)
        }
        j += 1
    }
}

function stage1_driver_pkg_walk_x_files(root: string) -> [string] {
    let mutable acc: [string] = []
    stage1_driver_pkg_walk_x(root, "", acc)
    filesystem.sort_strings(acc)
    return acc
}

function stage1_driver_pkg_collect_under(cwd_abs: string, root: string) -> [string] {
    let rels = stage1_driver_pkg_walk_x_files(root)
    let mutable out: [string] = []
    let mutable i = 0
    while i < rels.length() {
        let abs = stage1_driver_collapse_path(root + "/" + rels[i])
        out.push(stage1_driver_pkg_relpath(cwd_abs, abs))
        i += 1
    }
    filesystem.sort_strings(out)
    return out
}

function stage1_driver_pkg_sort_dedupe(items: [string]) -> [string] {
    let sorted = stage1_driver_list_sort_strings(items)
    let mutable out: [string] = []
    let mutable i = 0
    while i < sorted.length() {
        if i == 0 or sorted[i] != sorted[i - 1] then {
            out.push(sorted[i])
        }
        i += 1
    }
    return out
}

function stage1_driver_pkg_ancestors(dir: string) -> [string] {
    let mutable out: [string] = []
    let mutable current = stage1_driver_collapse_path(stage1_driver_normalize_slashes(dir))
    let mutable running = true
    while running {
        out.push(current)
        let parent = stage1_driver_posix_parent(current)
        if parent == current then {
            running = false
        } else {
            current = parent
        }
    }
    return out
}

function stage1_driver_work_contains_whitespace(value: string) -> boolean {
    let mutable i = 0
    while i < value.length() {
        let ch = value[i]
        if ch == ' ' or ch == '\t' or ch == '\n' or ch == '\r' then {
            return true
        }
        i += 1
    }
    return false
}

function stage1_driver_work_parse_string(text: string) -> Result<[string], string> {
    let lines = stage1_driver_split_lines(text)
    let mutable dirs: [string] = []
    let mutable error = ""
    let mutable idx = 0
    while idx < lines.length() and error == "" {
        let lineno = idx + 1
        let stripped = stage1_driver_mod_strip_comment(lines[idx])
        let line = strings.trim(stripped)
        if line != "" then {
            let words = stage1_driver_mod_words_of_line(line)
            if words.length() > 0 then {
                let word = words[0]
                if word == "use" then {
                    if words.length() == 1 then {
                        error = "x.work:" + string(lineno) + ": error: missing directory after `use`"
                    } else if words.length() > 2 then {
                        error = "x.work:" + string(lineno) + ": error: unexpected token `" + words[1] + "` after use directory"
                    } else {
                        let d = words[1]
                        if stage1_driver_work_contains_whitespace(d) then {
                            error = "x.work:" + string(lineno) + ": error: use directory must not contain whitespace"
                        } else {
                            dirs.push(stage1_driver_strip_trailing_seps(stage1_driver_normalize_slashes(d)))
                        }
                    }
                } else {
                    error = "x.work:" + string(lineno) + ": error: unknown directive `" + word + "`"
                }
            }
        }
        idx += 1
    }
    if error != "" then {
        return Result.error(problem: error)
    }
    return Result.ok(value: dirs)
}

function stage1_driver_work_resolve_dir(root: string, raw: string) -> string {
    let mutable combined = raw
    if path.is_relative(raw) then {
        combined = stage1_driver_join_posix(root, raw)
    }
    return stage1_driver_collapse_path(stage1_driver_normalize_slashes(combined))
}

function stage1_driver_work_dedupe(root: string, tokens: [string]) -> [string] {
    let mutable out: [string] = []
    let mutable seen: [string] = []
    let mutable i = 0
    while i < tokens.length() {
        let resolved = stage1_driver_work_resolve_dir(root, tokens[i])
        let mutable key = resolved
        if os.is_windows() then {
            key = strings.to_ascii_lower(resolved)
        }
        let mutable found = false
        let mutable j = 0
        while j < seen.length() {
            if seen[j] == key then {
                found = true
            }
            j += 1
        }
        if not found then {
            seen.push(key)
            out.push(tokens[i])
        }
        i += 1
    }
    return out
}

function stage1_driver_work_load_file(path_text: string) -> Result<[string], string> {
    when filesystem.read_text(path_text) is {
        Result.ok(value: text) => {
            return stage1_driver_work_parse_string(text)
        }
        Result.error(problem: e) => {
            return Result.error(problem:
                "x.work: error: cannot read `" + path_text + "`: " + e.message)
        }
    }
    return Result.error(problem: "unreachable")
}

function stage1_driver_work_workspace_roots(root_dir: string) -> Result<[string], string> {
    let root = stage1_driver_collapse_path(stage1_driver_normalize_slashes(root_dir))
    let work_file = stage1_driver_join_posix(root, "x.work")
    if not filesystem.is_file(work_file) then {
        return Result.error(problem: "x.work: error: `" + work_file + "` does not exist")
    }
    when stage1_driver_work_load_file(work_file) is {
        Result.error(problem: message) => {
            return Result.error(problem: message)
        }
        Result.ok(value: dirs) => {
            let unique = stage1_driver_work_dedupe(root, dirs)
            let mutable module_dirs: [string] = []
            let mutable i = 0
            while i < unique.length() {
                let raw = unique[i]
                let resolved = stage1_driver_work_resolve_dir(root, raw)
                if not filesystem.is_directory(resolved) then {
                    return Result.error(problem:
                        "x.work: module directory `" + raw + "` does not exist")
                }
                if not filesystem.is_file(stage1_driver_join_posix(resolved, "x.mod")) then {
                    return Result.error(problem:
                        "x.work: module directory `" + raw + "` does not contain x.mod")
                }
                module_dirs.push(resolved)
                i += 1
            }
            return Result.ok(value: module_dirs)
        }
    }
    return Result.error(problem: "unreachable")
}

function stage1_driver_pkg_expand_dots(cwd_abs: string) -> Result<[string], string> {
    let ancestors = stage1_driver_pkg_ancestors(cwd_abs)
    let mutable found_kind = ""
    let mutable found_dir = cwd_abs
    let mutable running = true
    let mutable i = 0
    while i < ancestors.length() and running {
        let d = ancestors[i]
        if filesystem.is_file(stage1_driver_join_posix(d, "x.work")) then {
            found_kind = "work"
            found_dir = d
            running = false
        } else if filesystem.exists(stage1_driver_join_posix(d, "x.mod")) then {
            found_kind = "module"
            found_dir = d
            running = false
        }
        i += 1
    }
    if found_kind == "work" then {
        when stage1_driver_work_workspace_roots(found_dir) is {
            Result.error(problem: message) => {
                return Result.error(problem: message)
            }
            Result.ok(value: module_dirs) => {
                let mutable all: [string] = []
                let mutable j = 0
                while j < module_dirs.length() {
                    let under = stage1_driver_pkg_collect_under(cwd_abs, module_dirs[j])
                    let mutable k = 0
                    while k < under.length() {
                        all.push(under[k])
                        k += 1
                    }
                    j += 1
                }
                return Result.ok(value: stage1_driver_pkg_sort_dedupe(all))
            }
        }
    }
    return Result.ok(value: stage1_driver_pkg_collect_under(cwd_abs, found_dir))
}

function stage1_driver_pkg_resolve_target(cwd_abs: string, p: string) -> string {
    if p == "" or p == "." then {
        return cwd_abs
    }
    if path.is_relative(p) then {
        let joined = stage1_driver_join_posix(cwd_abs, p)
        return stage1_driver_collapse_path(stage1_driver_normalize_slashes(joined))
    }
    return stage1_driver_collapse_path(p)
}

function stage1_driver_pkg_expand_files(pattern: string, cwd: string) -> Result<[string], string> {
    if pattern == "" then {
        return Result.error(problem: "empty package pattern")
    }
    let cwd_abs = stage1_driver_absolute_posix_at(cwd, cwd)
    let np = stage1_driver_normalize_slashes(pattern)
    if np == "..." or np == "./..." then {
        return stage1_driver_pkg_expand_dots(cwd_abs)
    }
    if strings.ends_with(np, "/...") then {
        let prefix = np[from 0 until np.length() - 4]
        let mutable target_path = cwd_abs
        if prefix != "" and prefix != "." and prefix != "./" then {
            if path.is_relative(prefix) then {
                let joined = stage1_driver_join_posix(cwd_abs, prefix)
                target_path = stage1_driver_collapse_path(stage1_driver_normalize_slashes(joined))
            } else {
                target_path = stage1_driver_collapse_path(prefix)
            }
        }
        let mutable shown = prefix
        if shown == "" then {
            shown = "."
        }
        if not filesystem.exists(target_path) then {
            return Result.error(problem: "directory `" + shown + "` does not exist")
        }
        if not filesystem.is_directory(target_path) then {
            return Result.error(problem: "`" + shown + "` is not a directory")
        }
        return Result.ok(value: stage1_driver_pkg_collect_under(cwd_abs, target_path))
    }
    if stage1_driver_pkg_has_ellipsis(np) then {
        return Result.error(problem: "invalid package pattern `" + pattern + "`")
    }
    let raw = stage1_driver_strip_trailing_seps(np)
    let target_path = stage1_driver_pkg_resolve_target(cwd_abs, raw)
    if filesystem.is_directory(target_path) then {
        let mutable names: [string] = []
        when filesystem.list_directory(target_path) is {
            Result.ok(value: entries) => {
                let mutable i = 0
                while i < entries.length() {
                    names.push(entries[i].name)
                    i += 1
                }
                filesystem.sort_strings(names)
            }
            Result.error(problem: e) => {
                return Result.error(problem: e.message)
            }
        }
        let mutable files: [string] = []
        let mutable j = 0
        while j < names.length() {
            let entry = names[j]
            let child = stage1_driver_join_posix(target_path, entry)
            if filesystem.is_file(child) and strings.ends_with(entry, ".x") then {
                let abs = stage1_driver_collapse_path(child)
                files.push(stage1_driver_pkg_relpath(cwd_abs, abs))
            }
            j += 1
        }
        filesystem.sort_strings(files)
        return Result.ok(value: files)
    }
    if filesystem.is_file(target_path) then {
        if strings.ends_with(raw, ".x") then {
            let mutable single: [string] = []
            single.push(np)
            return Result.ok(value: single)
        }
        return Result.error(problem: "`" + pattern + "` is not an X source file")
    }
    return Result.error(problem: "`" + pattern + "` does not exist")
}

// ---------------------------------------------------------------- test helpers
//
// Pure-ish helpers for `x test` mirroring compiler/lib/xcli_test.ml option
// parsing, discovery, filtering, output formatting and JSON rendering.
// Process execution (with timeout) stays in stage1_main.x.

function stage1_driver_parse_positive_float(raw: string) -> Option<float> {
    let (status, value) = floattext.parse(raw)
    if status == 0 and value > 0.0 then {
        return Option.some(value: value)
    }
    return Option.none
}

function stage1_driver_parse_positive_int(raw: string) -> Option<integer> {
    if raw == "" then {
        return Option.none
    }
    let length = raw.length()
    let mutable pos = 0
    if raw[0] == '+' then {
        pos = 1
    }
    if pos >= length then {
        return Option.none
    }
    let mutable value = 0
    while pos < length {
        let code = raw[pos] as integer
        if code < 48 or code > 57 then {
            return Option.none
        }
        if value > 1000000000 then {
            return Option.none
        }
        value = value * 10 + (code - 48)
        pos += 1
    }
    if value < 1 then {
        return Option.none
    }
    return Option.some(value: value)
}

function stage1_driver_trim_fixed_tail(text: string) -> string {
    if not strings.contains(text, ".") then {
        return text
    }
    let mutable stop = text.length()
    while stop > 0 and text[stop - 1] == '0' {
        stop -= 1
    }
    if stop > 0 and text[stop - 1] == '.' then {
        stop -= 1
    }
    if stop <= 0 then {
        return "0"
    }
    return text[from 0 until stop]
}

function stage1_driver_trim_scientific_mantissa(text: string) -> string {
    when strings.index_char(text, 'e') is {
        Option.some(value: idx) => {
            let mantissa = text[from 0 until idx]
            let rest = text[from idx until text.length()]
            return stage1_driver_trim_fixed_tail(mantissa) + rest
        }
        Option.none => { }
    }
    return text
}

// Formats a positive finite float like OCaml `Printf "%g"` (6 significant
// digits, fixed for decimal exponents in [-4, 5), scientific otherwise).
function stage1_driver_format_seconds(value: float) -> string {
    if value <= 0.0 then {
        return "0"
    }
    let sci = floattext.scientific(value, 5)
    let mutable e_index = -1
    when strings.index_char(sci, 'e') is {
        Option.some(value: idx) => {
            e_index = idx
        }
        Option.none => { }
    }
    if e_index < 0 then {
        return sci
    }
    let exp_text = sci[from e_index + 1 until sci.length()]
    let mutable pos = 0
    let mutable sign = 1
    if exp_text.length() > 0 then {
        if exp_text[0] == '-' then {
            sign = -1
            pos = 1
        } else if exp_text[0] == '+' then {
            pos = 1
        }
    }
    let mutable exp_abs = 0
    while pos < exp_text.length() {
        let code = exp_text[pos] as integer
        if code >= 48 and code <= 57 then {
            exp_abs = exp_abs * 10 + (code - 48)
        }
        pos += 1
    }
    let decimal_exp = exp_abs * sign
    if decimal_exp >= -4 and decimal_exp < 6 then {
        let digits = 5 - decimal_exp
        let fixed_text = floattext.fixed(value, digits)
        return stage1_driver_trim_fixed_tail(fixed_text)
    }
    return stage1_driver_trim_scientific_mantissa(sci)
}

choice Stage1DriverShuffleMode {
    shuffle_off,
    shuffle_on,
    shuffle_seed(value: integer),
}

choice Stage1DriverVetMode {
    vet_off,
    vet_list,
    vet_all,
}

record Stage1DriverTestArgs {
    verbose: boolean,
    run_filter: string,
    has_run_filter: boolean,
    skip_filter: string,
    has_skip_filter: boolean,
    shuffle_mode: Stage1DriverShuffleMode,
    short: boolean,
    json: boolean,
    timeout_seconds: float,
    timeout_text: string,
    count: integer,
    list_only: boolean,
    failfast: boolean,
    fullpath: boolean,
    print_commands: boolean,
    vet_mode: Stage1DriverVetMode,
    parallel: integer,
    compile_only: boolean,
    has_output: boolean,
    output: string,
    has_output_dir: boolean,
    output_dir: string,
    compile_outputs: [(string, string)],
    has_exec_wrapper: boolean,
    exec_wrapper: [string],
    program_args: [string],
    includes: [string],
    paths: [string],
    help: boolean,
    error: string,
}

// Mirrors OCaml `int_of_string_opt` for the subset `-shuffle` and `-count`
// accept: an optional sign, decimal digits, 0x/0o/0b prefixes and underscores
// between digits.
function stage1_driver_parse_int_option(raw: string) -> Option<integer> {
    if raw == "" then {
        return Option.none
    }
    let length = raw.length()
    let mutable pos = 0
    let mutable negative = false
    if raw[0] == '+' then {
        pos = 1
    } else if raw[0] == '-' then {
        negative = true
        pos = 1
    }
    if pos >= length then {
        return Option.none
    }
    let mutable radix = 10
    if pos + 1 < length and raw[pos] == '0' then {
        let marker = raw[pos + 1]
        if marker == 'x' or marker == 'X' then {
            radix = 16
            pos += 2
        } else if marker == 'o' or marker == 'O' then {
            radix = 8
            pos += 2
        } else if marker == 'b' or marker == 'B' then {
            radix = 2
            pos += 2
        }
    }
    if pos >= length then {
        return Option.none
    }
    let mutable value = 0
    let mutable digits_seen = 0
    while pos < length {
        let code = raw[pos] as integer
        if code == 95 then {
            if digits_seen == 0 or pos + 1 >= length then {
                return Option.none
            }
        } else {
            let mutable digit = -1
            if code >= 48 and code <= 57 then {
                digit = code - 48
            } else if code >= 97 and code <= 102 then {
                digit = code - 87
            } else if code >= 65 and code <= 70 then {
                digit = code - 55
            }
            if digit < 0 or digit >= radix then {
                return Option.none
            }
            if value > (4611686018427387903 - digit) / radix then {
                return Option.none
            }
            value = value * radix + digit
            digits_seen += 1
        }
        pos += 1
    }
    if digits_seen == 0 then {
        return Option.none
    }
    if negative then {
        return Option.some(value: 0 - value)
    }
    return Option.some(value: value)
}

function stage1_driver_parse_shuffle_mode(value: string) -> Result<Stage1DriverShuffleMode, string> {
    if value == "off" then {
        return Result.ok(value: Stage1DriverShuffleMode.shuffle_off)
    }
    if value == "on" then {
        return Result.ok(value: Stage1DriverShuffleMode.shuffle_on)
    }
    when stage1_driver_parse_int_option(value) is {
        Option.some(value: n) => {
            if n >= 0 then {
                return Result.ok(value: Stage1DriverShuffleMode.shuffle_seed(value: n))
            }
        }
        Option.none => { }
    }
    return Result.error(problem: "invalid shuffle value `" + value + "` (expected off, on, or a non-negative integer seed)")
}

function stage1_driver_parse_test_vet_mode(value: string) -> Result<Stage1DriverVetMode, string> {
    if value == "off" then {
        return Result.ok(value: Stage1DriverVetMode.vet_off)
    }
    if value == "list" then {
        return Result.ok(value: Stage1DriverVetMode.vet_list)
    }
    if value == "all" then {
        return Result.ok(value: Stage1DriverVetMode.vet_all)
    }
    return Result.error(problem: "invalid vet value `" + value + "` (expected off, list, or all)")
}

function stage1_driver_test_vet_enabled(mode: Stage1DriverVetMode) -> boolean {
    when mode is {
        Stage1DriverVetMode.vet_off => { return false }
        Stage1DriverVetMode.vet_list => { return true }
        Stage1DriverVetMode.vet_all => { return true }
    }
    return false
}

// Mirrors xcli_test.ml `parse_positive_opt`: int_of_string_opt then >= 1.
function stage1_driver_parse_positive_option(raw: string, opt: string) -> Result<integer, string> {
    when stage1_driver_parse_int_option(raw) is {
        Option.some(value: n) => {
            if n >= 1 then {
                return Result.ok(value: n)
            }
        }
        Option.none => { }
    }
    return Result.error(problem: "invalid " + opt + " value `" + raw + "` (expected a positive integer)")
}

function stage1_driver_test_resolve_exe_path(raw: string) -> string {
    if os.is_windows() and not strings.ends_with(raw, ".exe") then {
        return raw + ".exe"
    }
    return raw
}

function stage1_driver_test_default_compile_output(test_case: Stage1DriverTestCase) -> string {
    return stage1_driver_test_resolve_exe_path(test_case.name + ".test")
}

// Mirrors xcli_test.ml relative_path_stem: sanitized stem of the test path
// relative to cwd (or its basename when outside cwd), without the `.x` suffix.
function stage1_driver_test_relative_path_stem(test_case: Stage1DriverTestCase) -> string {
    let abs = stage1_driver_absolute_posix(test_case.fs_path)
    let cwd = stage1_driver_absolute_posix(stage1_driver_env_current_directory())
    let mutable cwd_prefix = cwd
    if not strings.ends_with(cwd_prefix, "/") then {
        cwd_prefix = cwd_prefix + "/"
    }
    let mutable rel = stage1_driver_posix_basename(abs)
    when strings.cut_prefix(abs, cwd_prefix) is {
        Option.some(value: rest) => {
            if rest != "" then {
                rel = rest
            }
        }
        Option.none => { }
    }
    if strings.ends_with(rel, ".x") then {
        return rel[from 0 until rel.length() - 2]
    }
    return rel
}

function stage1_driver_test_path_qualified_stem(test_case: Stage1DriverTestCase) -> string {
    let rel = stage1_driver_test_relative_path_stem(test_case)
    let mutable out = new_string_builder()
    let mutable i = 0
    while i < rel.length() {
        let code = rel[i] as integer
        if ((code >= 97 and code <= 122) or (code >= 65 and code <= 90)
            or (code >= 48 and code <= 57) or code == 95 or code == 45 or code == 46) then {
            out.append_char(rel[i])
        } else {
            out.append_char('_')
        }
        i += 1
    }
    return out.to_string()
}

function stage1_driver_test_join_output_dir(dir: string, name: string) -> string {
    let stripped = stage1_driver_strip_trailing_seps(dir)
    if stripped == "." then {
        return name
    }
    return path.join([stripped, name])
}

function stage1_driver_test_collision_key(name: string) -> string {
    if os.is_windows() then {
        return strings.to_ascii_lower(name)
    }
    return name
}

function stage1_driver_test_lookup_compile_output(pairs: [(string, string)], display: string) -> Option<string> {
    let mutable i = 0
    while i < pairs.length() {
        let (key, out) = pairs[i]
        if key == display then {
            return Option.some(value: out)
        }
        i += 1
    }
    return Option.none
}

function stage1_driver_test_default_compile_output_for(
    args: Stage1DriverTestArgs,
    test_case: Stage1DriverTestCase) -> string {
    when stage1_driver_test_lookup_compile_output(args.compile_outputs, test_case.display) is {
        Option.some(value: out) => { return out }
        Option.none => { }
    }
    return stage1_driver_test_default_compile_output(test_case)
}

// Mirrors xcli_test.ml resolve_compile_outputs: legacy duplicate-stem
// detection without -outputdir; under -outputdir, shared stems switch to a
// sanitized relative path stem and remaining collisions are usage errors.
function stage1_driver_test_resolve_compile_outputs(
    args: Stage1DriverTestArgs,
    selected: [Stage1DriverTestCase]) -> Result<[(string, string)], string> {
    let mutable result: [(string, string)] = []
    if not args.has_output_dir then {
        let mutable seen_outputs: [string] = []
        let mutable seen_displays: [string] = []
        let mutable i = 0
        while i < selected.length() {
            let out_text = stage1_driver_test_default_compile_output(selected[i])
            let mutable found = -1
            let mutable k = 0
            while k < seen_outputs.length() {
                if seen_outputs[k] == out_text and found < 0 then {
                    found = k
                }
                k += 1
            }
            if found >= 0 then {
                return Result.error(problem:
                    "duplicate default output `" + out_text + "` for `" + selected[i].display
                    + "` and `" + seen_displays[found] + "`; use -o with a single test")
            }
            seen_outputs.push(out_text)
            seen_displays.push(selected[i].display)
            i += 1
        }
        return Result.ok(value: result)
    }
    let n = selected.length()
    let mutable base: [string] = []
    let mutable qualified: [string] = []
    let mutable use_qualified: [boolean] = []
    let mutable names: [string] = []
    let mutable i = 0
    while i < n {
        base.push(selected[i].name + ".test")
        qualified.push(stage1_driver_test_path_qualified_stem(selected[i]) + ".test")
        use_qualified.push(false)
        names.push("")
        i += 1
    }
    let mutable running = true
    while running {
        i = 0
        while i < n {
            if use_qualified[i] then {
                names[i] = qualified[i]
            } else {
                names[i] = base[i]
            }
            i += 1
        }
        let mutable collided: [integer] = []
        i = 0
        while i < n {
            let ki = stage1_driver_test_collision_key(names[i])
            let mutable j = 0
            let mutable hit = false
            while j < n {
                if j != i and stage1_driver_test_collision_key(names[j]) == ki then {
                    hit = true
                }
                j += 1
            }
            if hit then {
                collided.push(i)
            }
            i += 1
        }
        if collided.length() == 0 then {
            running = false
        } else {
            let mutable changed = false
            i = 0
            while i < collided.length() {
                let idx = collided[i]
                if not use_qualified[idx] then {
                    use_qualified[idx] = true
                    changed = true
                }
                i += 1
            }
            if not changed then {
                let cidx = collided[0]
                let ck = stage1_driver_test_collision_key(names[cidx])
                let mutable a = -1
                let mutable b = -1
                i = 0
                while i < n {
                    if stage1_driver_test_collision_key(names[i]) == ck then {
                        if a < 0 or i > a then {
                            b = a
                            a = i
                        } else if b < 0 or i > b then {
                            b = i
                        }
                    }
                    i += 1
                }
                let out = stage1_driver_test_join_output_dir(args.output_dir,
                    stage1_driver_test_resolve_exe_path(names[a]))
                return Result.error(problem:
                    "duplicate default output `" + out + "` for `" + selected[a].display
                    + "` and `" + selected[b].display + "`; use -o with a single test")
            }
        }
    }
    i = 0
    while i < n {
        result.push((selected[i].display,
            stage1_driver_test_join_output_dir(args.output_dir,
                stage1_driver_test_resolve_exe_path(names[i]))))
        i += 1
    }
    return Result.ok(value: result)
}

function stage1_driver_test_mkdir_p(dir: string) -> Result<unit, string> {
    if dir == "" or dir == "." or filesystem.is_directory(dir) then {
        return Result.ok(value: ())
    }
    if filesystem.exists(dir) then {
        return Result.error(problem: dir + " exists and is not a directory")
    }
    let parent = path.directory_name(dir)
    if parent != dir then {
        when stage1_driver_test_mkdir_p(parent) is {
            Result.ok(value: _) => { }
            Result.error(problem: message) => {
                return Result.error(problem: message)
            }
        }
    }
    when filesystem.create_directory(dir) is {
        Result.ok(value: _) => { }
        Result.error(problem: e) => {
            if not filesystem.is_directory(dir) then {
                return Result.error(problem: e.message)
            }
        }
    }
    return Result.ok(value: ())
}

// Mirrors xcli_test.ml ensure_output_dir: strip trailing separators, create
// missing parents, and map failures to the same output-directory messages.
function stage1_driver_test_ensure_output_dir(dir: string) -> Result<unit, string> {
    let stripped = stage1_driver_strip_trailing_seps(dir)
    when stage1_driver_test_mkdir_p(stripped) is {
        Result.error(problem: message) => {
            return Result.error(problem:
                "cannot create output directory `" + stripped + "`: " + message)
        }
        Result.ok(value: _) => { }
    }
    if not filesystem.is_directory(stripped) then {
        return Result.error(problem:
            "output directory `" + stripped + "` is not a directory")
    }
    return Result.ok(value: ())
}

// Mirrors xcli_test.ml parse_args (callers filter global options first).
function stage1_driver_parse_test_args(args: [string], verbose_initial: boolean) -> Stage1DriverTestArgs {
    let mutable verbose = verbose_initial
    let mutable run_filter = ""
    let mutable has_run_filter = false
    let mutable skip_filter = ""
    let mutable has_skip_filter = false
    let mutable shuffle_mode = Stage1DriverShuffleMode.shuffle_off
    let mutable short = false
    let mutable json = false
    let mutable timeout_seconds = 120.0
    let mutable timeout_text = "120"
    let mutable count = 1
    let mutable list_only = false
    let mutable failfast = false
    let mutable fullpath = false
    let mutable print_commands = false
    let mutable vet_mode = Stage1DriverVetMode.vet_off
    let mutable parallel = 1
    let mutable compile_only = false
    let mutable has_output = false
    let mutable output = ""
    let mutable has_output_dir = false
    let mutable output_dir = ""
    let mutable has_exec_wrapper = false
    let mutable exec_wrapper: [string] = []
    let mutable program_args: [string] = []
    let mutable includes: [string] = []
    let mutable paths: [string] = []
    let mutable help = false
    let mutable error = ""
    let mutable i = 0
    while i < args.length() and error == "" and not help {
        let step = stage1_driver_cli_global_step(args, i)
        if step.error != "" then {
            error = step.error
        } else if step.consumed > 0 then {
            if step.verbose then {
                verbose = true
            }
            i += step.consumed
        } else {
            let token = args[i]
            if token == "--help" or token == "-h" then {
                help = true
            } else if token == "-v" or token == "--verbose" then {
                verbose = true
                i += 1
            } else if token == "-q" or token == "--quiet" then {
                i += 1
            } else if token == "-json" or token == "--json" then {
                json = true
                i += 1
            } else if token == "--message-format" then {
                if i + 1 >= args.length() then {
                    error = "option `--message-format` requires a value"
                } else {
                    let value = args[i + 1]
                    if value == "json" then {
                        json = true
                        i += 2
                    } else {
                        error = stage1_driver_message_format_error(value)
                    }
                }
            } else if token == "--message-format=json" then {
                json = true
                i += 1
            } else if strings.starts_with(token, "--message-format=") then {
                when strings.cut_prefix(token, "--message-format=") is {
                    Option.some(value: value) => {
                        if value == "json" then {
                            json = true
                            i += 1
                        } else {
                            error = stage1_driver_message_format_error(value)
                        }
                    }
                    Option.none => {
                        error = "unknown option `" + token + "`"
                    }
                }
            } else if token == "-run" or token == "-k" then {
                if i + 1 >= args.length() then {
                    error = "option `" + token + "` requires a value"
                } else {
                    run_filter = args[i + 1]
                    has_run_filter = true
                    i += 2
                }
            } else if token == "-skip" then {
                if i + 1 >= args.length() then {
                    error = "option `-skip` requires a value"
                } else {
                    skip_filter = args[i + 1]
                    has_skip_filter = true
                    i += 2
                }
            } else if token == "-shuffle" then {
                if i + 1 >= args.length() then {
                    error = "option `-shuffle` requires a value"
                } else {
                    when stage1_driver_parse_shuffle_mode(args[i + 1]) is {
                        Result.ok(value: mode) => {
                            shuffle_mode = mode
                            i += 2
                        }
                        Result.error(problem: message) => {
                            error = message
                        }
                    }
                }
            } else if strings.starts_with(token, "-shuffle=") then {
                when strings.cut_prefix(token, "-shuffle=") is {
                    Option.some(value: value) => {
                        when stage1_driver_parse_shuffle_mode(value) is {
                            Result.ok(value: mode) => {
                                shuffle_mode = mode
                                i += 1
                            }
                            Result.error(problem: message) => {
                                error = message
                            }
                        }
                    }
                    Option.none => {
                        i += 1
                    }
                }
            } else if token == "-short" then {
                short = true
                i += 1
            } else if token == "-timeout" then {
                if i + 1 >= args.length() then {
                    error = "option `-timeout` requires a value"
                } else {
                    let raw = args[i + 1]
                    when stage1_driver_parse_positive_float(raw) is {
                        Option.some(value: seconds) => {
                            timeout_seconds = seconds
                            timeout_text = stage1_driver_format_seconds(seconds)
                            i += 2
                        }
                        Option.none => {
                            error = "invalid timeout `" + raw + "` (expected a positive number of seconds)"
                        }
                    }
                }
            } else if token == "-count" then {
                if i + 1 >= args.length() then {
                    error = "option `-count` requires a value"
                } else {
                    let raw = args[i + 1]
                    when stage1_driver_parse_positive_int(raw) is {
                        Option.some(value: parsed_count) => {
                            count = parsed_count
                            i += 2
                        }
                        Option.none => {
                            error = "invalid count `" + raw + "` (expected a positive integer)"
                        }
                    }
                }
            } else if token == "-list" then {
                list_only = true
                i += 1
            } else if token == "-failfast" then {
                failfast = true
                i += 1
            } else if token == "-fullpath" then {
                fullpath = true
                i += 1
            } else if token == "-x" then {
                print_commands = true
                i += 1
            } else if token == "-vet" then {
                if i + 1 >= args.length() then {
                    error = "option `-vet` requires a value"
                } else {
                    when stage1_driver_parse_test_vet_mode(args[i + 1]) is {
                        Result.ok(value: mode) => {
                            vet_mode = mode
                            i += 2
                        }
                        Result.error(problem: message) => {
                            error = message
                        }
                    }
                }
            } else if strings.starts_with(token, "-vet=") then {
                when strings.cut_prefix(token, "-vet=") is {
                    Option.some(value: value) => {
                        when stage1_driver_parse_test_vet_mode(value) is {
                            Result.ok(value: mode) => {
                                vet_mode = mode
                                i += 1
                            }
                            Result.error(problem: message) => {
                                error = message
                            }
                        }
                    }
                    Option.none => {
                        i += 1
                    }
                }
            } else if token == "-parallel" then {
                if i + 1 >= args.length() then {
                    error = "option `-parallel` requires a value"
                } else {
                    when stage1_driver_parse_positive_option(args[i + 1], "-parallel") is {
                        Result.ok(value: n) => {
                            parallel = n
                            i += 2
                        }
                        Result.error(problem: message) => {
                            error = message
                        }
                    }
                }
            } else if strings.starts_with(token, "-parallel=") then {
                when strings.cut_prefix(token, "-parallel=") is {
                    Option.some(value: value) => {
                        when stage1_driver_parse_positive_option(value, "-parallel") is {
                            Result.ok(value: n) => {
                                parallel = n
                                i += 1
                            }
                            Result.error(problem: message) => {
                                error = message
                            }
                        }
                    }
                    Option.none => {
                        i += 1
                    }
                }
            } else if token == "-p" then {
                if i + 1 >= args.length() then {
                    error = "option `-p` requires a value"
                } else {
                    when stage1_driver_parse_positive_option(args[i + 1], "-p") is {
                        Result.ok(value: n) => {
                            parallel = n
                            i += 2
                        }
                        Result.error(problem: message) => {
                            error = message
                        }
                    }
                }
            } else if strings.starts_with(token, "-p=") then {
                when strings.cut_prefix(token, "-p=") is {
                    Option.some(value: value) => {
                        when stage1_driver_parse_positive_option(value, "-p") is {
                            Result.ok(value: n) => {
                                parallel = n
                                i += 1
                            }
                            Result.error(problem: message) => {
                                error = message
                            }
                        }
                    }
                    Option.none => {
                        i += 1
                    }
                }
            } else if token == "-c" then {
                compile_only = true
                i += 1
            } else if token == "-o" then {
                if i + 1 >= args.length() then {
                    error = "option `-o` requires a value"
                } else {
                    has_output = true
                    output = args[i + 1]
                    i += 2
                }
            } else if token == "-outputdir" then {
                if i + 1 >= args.length() then {
                    error = "option `-outputdir` requires a value"
                } else {
                    let value = args[i + 1]
                    if value == "" then {
                        error = "option `-outputdir` requires a non-empty directory"
                    } else if filesystem.exists(value) and not filesystem.is_directory(value) then {
                        error = "output directory `" + value + "` exists and is not a directory"
                    } else {
                        has_output_dir = true
                        output_dir = value
                        i += 2
                    }
                }
            } else if strings.starts_with(token, "-outputdir=") then {
                when strings.cut_prefix(token, "-outputdir=") is {
                    Option.some(value: value) => {
                        if value == "" then {
                            error = "option `-outputdir` requires a non-empty directory"
                        } else if filesystem.exists(value) and not filesystem.is_directory(value) then {
                            error = "output directory `" + value + "` exists and is not a directory"
                        } else {
                            has_output_dir = true
                            output_dir = value
                            i += 1
                        }
                    }
                    Option.none => {
                        i += 1
                    }
                }
            } else if token == "-exec" then {
                if i + 1 >= args.length() then {
                    error = "option `-exec` requires a value"
                } else {
                    let words = stage1_driver_split_words(args[i + 1])
                    if words.length() == 0 then {
                        error = "option `-exec` requires a non-empty command"
                    } else {
                        has_exec_wrapper = true
                        exec_wrapper = words
                        i += 2
                    }
                }
            } else if token == "-args" then {
                let mutable k = i + 1
                while k < args.length() {
                    program_args.push(args[k])
                    k += 1
                }
                i = args.length()
            } else if token == "-I" then {
                if i + 1 >= args.length() then {
                    error = "option `-I` requires a value"
                } else {
                    let value = args[i + 1]
                    let dir_error = stage1_driver_include_dir_error(value)
                    if dir_error != "" then {
                        error = dir_error
                    } else {
                        includes = stage1_driver_include_add(includes, value)
                        i += 2
                    }
                }
            } else if token.length() > 2 and strings.starts_with(token, "-I") then {
                when strings.cut_prefix(token, "-I") is {
                    Option.some(value: value) => {
                        let dir_error = stage1_driver_include_dir_error(value)
                        if dir_error != "" then {
                            error = dir_error
                        } else {
                            includes = stage1_driver_include_add(includes, value)
                            i += 1
                        }
                    }
                    Option.none => {
                        error = "unknown option `" + token + "`"
                    }
                }
            } else if stage1_driver_cli_is_option(token) then {
                error = "unknown option `" + token + "`"
            } else {
                paths.push(token)
                i += 1
            }
        }
    }
    if error == "" and has_output then {
        if not compile_only then {
            error = "option `-o` requires `-c`"
        } else if output == "" then {
            error = "option `-o` requires a non-empty path"
        } else {
            let resolved = stage1_driver_test_resolve_exe_path(output)
            if stage1_driver_ends_with_sep(output) or filesystem.is_directory(output) or filesystem.is_directory(resolved) then {
                error = "option `-o` requires a file path, not a directory `" + output + "`"
            }
        }
    }
    if error == "" and compile_only and list_only then {
        error = "cannot combine `-c` with `-list`"
    }
    if error == "" and has_output and has_output_dir then {
        error = "cannot combine `-o` with `-outputdir`"
    }
    return Stage1DriverTestArgs(
        verbose: verbose,
        run_filter: run_filter,
        has_run_filter: has_run_filter,
        skip_filter: skip_filter,
        has_skip_filter: has_skip_filter,
        shuffle_mode: shuffle_mode,
        short: short,
        json: json,
        timeout_seconds: timeout_seconds,
        timeout_text: timeout_text,
        count: count,
        list_only: list_only,
        failfast: failfast,
        fullpath: fullpath,
        print_commands: print_commands,
        vet_mode: vet_mode,
        parallel: parallel,
        compile_only: compile_only,
        has_output: has_output,
        output: output,
        has_output_dir: has_output_dir,
        output_dir: output_dir,
        compile_outputs: [],
        has_exec_wrapper: has_exec_wrapper,
        exec_wrapper: exec_wrapper,
        program_args: program_args,
        includes: includes,
        paths: paths,
        help: help,
        error: error)
}

function stage1_driver_test_name_of_display(display: string) -> string {
    let base = stage1_driver_posix_basename(display)
    if strings.ends_with(base, ".x") then {
        return base[from 0 until base.length() - 2]
    }
    return base
}

function stage1_driver_test_module_name_of_source(source: string) -> Option<string> {
    let lines = stage1_driver_split_lines(source)
    let mutable i = 0
    while i < lines.length() {
        let line = strings.trim(lines[i])
        if line == "" or strings.starts_with(line, "//") then {
            i += 1
        } else if strings.starts_with(line, "module ") then {
            let rest = strings.trim(line[from 7 until line.length()])
            let length = rest.length()
            let mutable end = 0
            while end < length {
                let code = rest[end] as integer
                let ok = (code >= 97 and code <= 122) or
                    (code >= 65 and code <= 90) or
                    (code >= 48 and code <= 57) or
                    code == 95
                if ok then {
                    end += 1
                } else {
                    break
                }
            }
            if end == 0 then {
                return Option.none
            }
            return Option.some(value: rest[from 0 until end])
        } else {
            return Option.none
        }
    }
    return Option.none
}

function stage1_driver_test_out_path(fs_path: string) -> string {
    if strings.ends_with(fs_path, ".x") then {
        return fs_path[from 0 until fs_path.length() - 2] + ".out"
    }
    return fs_path + ".out"
}

function stage1_driver_test_truncate_text(text: string) -> string {
    let limit = 4000
    if text.length() <= limit then {
        return text
    }
    return text[from 0 until limit] + "\n...(truncated)"
}

function stage1_driver_test_stdout_mismatch(expected: string, actual: string) -> string {
    return "stdout mismatch\n--- expected ---\n" +
        stage1_driver_test_truncate_text(expected) +
        "\n--- actual ---\n" +
        stage1_driver_test_truncate_text(actual)
}

record Stage1DriverTestOutcome {
    name: string,
    file: string,
    passed: boolean,
    exit_code: integer,
    duration_ms: integer,
    message: string,
    has_output: boolean,
    output: string,
    commands: [string],
}

// Deterministic Fisher-Yates shuffle using the Park-Miller multiplicative
// generator, mirroring xcli_test.ml shuffle_tests.
function stage1_driver_test_shuffle_tests(seed: integer, tests: [Stage1DriverTestCase]) -> [Stage1DriverTestCase] {
    let mutable arr: [Stage1DriverTestCase] = []
    let mutable i = 0
    while i < tests.length() {
        arr.push(tests[i])
        i += 1
    }
    let n = arr.length()
    let mutable state = seed % 2147483646 + 1
    i = n - 1
    while i >= 1 {
        state = (48271 * state) % 2147483647
        let j = state % (i + 1)
        let tmp = arr[i]
        arr[i] = arr[j]
        arr[j] = tmp
        i -= 1
    }
    return arr
}

function stage1_driver_test_outcome_json_with_commands(outcome: Stage1DriverTestOutcome, include_commands: boolean) -> string {
    let mutable out = new_string_builder()
    out.append("{{\"name\":\"")
    out.append(stage1_driver_json_escape(outcome.name))
    out.append("\",\"file\":\"")
    out.append(stage1_driver_json_escape(outcome.file))
    out.append("\",\"passed\":")
    if outcome.passed then {
        out.append("true")
    } else {
        out.append("false")
    }
    out.append(",\"exit_code\":")
    out.append(string(outcome.exit_code))
    out.append(",\"duration_ms\":")
    out.append(string(outcome.duration_ms))
    out.append(",\"message\":\"")
    out.append(stage1_driver_json_escape(outcome.message))
    out.append("\"")
    if outcome.has_output then {
        out.append(",\"output\":\"")
        out.append(stage1_driver_json_escape(outcome.output))
        out.append("\"")
    }
    if include_commands then {
        out.append(",\"commands\":[")
        let mutable ci = 0
        while ci < outcome.commands.length() {
            if ci > 0 then {
                out.append(",")
            }
            out.append("\"")
            out.append(stage1_driver_json_escape(outcome.commands[ci]))
            out.append("\"")
            ci += 1
        }
        out.append("]")
    }
    out.append("}}")
    return out.to_string()
}

function stage1_driver_test_outcome_json(outcome: Stage1DriverTestOutcome) -> string {
    return stage1_driver_test_outcome_json_with_commands(outcome, false)
}

function stage1_driver_test_render_json_with_seed(outcomes: [Stage1DriverTestOutcome], passed: integer, failed: integer, has_shuffle_seed: boolean, shuffle_seed: integer, include_commands: boolean) -> string {
    let mutable out = new_string_builder()
    out.append("{{\"ok\":")
    if failed == 0 then {
        out.append("true")
    } else {
        out.append("false")
    }
    out.append(",\"total\":")
    out.append(string(passed + failed))
    out.append(",\"passed\":")
    out.append(string(passed))
    out.append(",\"failed\":")
    out.append(string(failed))
    out.append(",")
    if has_shuffle_seed then {
        out.append("\"shuffle_seed\":")
        out.append(string(shuffle_seed))
        out.append(",")
    }
    out.append("\"tests\":[")
    let mutable i = 0
    while i < outcomes.length() {
        if i > 0 then {
            out.append(",")
        }
        out.append(stage1_driver_test_outcome_json_with_commands(outcomes[i], include_commands))
        i += 1
    }
    out.append("]}}\n")
    return out.to_string()
}

function stage1_driver_test_render_json(outcomes: [Stage1DriverTestOutcome], passed: integer, failed: integer) -> string {
    return stage1_driver_test_render_json_with_seed(outcomes, passed, failed, false, 0, false)
}

function stage1_driver_test_render_human(outcomes: [Stage1DriverTestOutcome], passed: integer, failed: integer) -> string {
    let mutable out = new_string_builder()
    let mutable i = 0
    while i < outcomes.length() {
        let outcome = outcomes[i]
        if outcome.passed then {
            out.append("ok   ")
            out.append(outcome.file)
            if outcome.has_output then {
                out.append(" -> ")
                out.append(outcome.output)
            }
            out.append(" (")
            out.append(string(outcome.duration_ms))
            out.append("ms)\n")
        } else {
            out.append("FAIL ")
            out.append(outcome.file)
            out.append(" (")
            out.append(string(outcome.duration_ms))
            out.append("ms)\n")
            let lines = strings.split(outcome.message, "\n")
            let mutable j = 0
            while j < lines.length() {
                out.append("  ")
                out.append(lines[j])
                out.append("\n")
                j += 1
            }
        }
        i += 1
    }
    out.append("ok ")
    out.append(string(passed))
    out.append("  failed ")
    out.append(string(failed))
    out.append("\n")
    return out.to_string()
}

record Stage1DriverTestRaw {
    fs_path: string,
    display: string,
}

record Stage1DriverTestCase {
    fs_path: string,
    display: string,
    name: string,
    has_module: boolean,
    module_name: string,
}

function stage1_driver_test_sort_raws(items: [Stage1DriverTestRaw]) -> [Stage1DriverTestRaw] {
    let mutable copy: [Stage1DriverTestRaw] = []
    let mutable i = 0
    while i < items.length() {
        copy.push(items[i])
        i += 1
    }
    let mutable index = 1
    while index < copy.length() {
        let value = copy[index]
        let mutable cursor = index
        while cursor > 0 and value.display < copy[cursor - 1].display {
            copy[cursor] = copy[cursor - 1]
            cursor -= 1
        }
        copy[cursor] = value
        index += 1
    }
    return copy
}

function stage1_driver_test_walk(dir: string, rel: string, mutable acc: [Stage1DriverTestRaw]) -> Result<unit, string> {
    let mutable names: [string] = []
    when filesystem.list_directory(dir) is {
        Result.ok(value: entries) => {
            let mutable i = 0
            while i < entries.length() {
                names.push(entries[i].name)
                i += 1
            }
            filesystem.sort_strings(names)
        }
        Result.error(problem: e) => {
            return Result.error(problem: dir + ": " + e.message)
        }
    }
    let mutable j = 0
    while j < names.length() {
        let entry = names[j]
        let child = path.join([dir, entry])
        let mutable rel_path = entry
        if rel != "" then {
            rel_path = rel + "/" + entry
        }
        if filesystem.is_directory(child) then {
            if entry == "_build" or entry == ".xcache" or entry == ".git" then {
                // skipped
            } else {
                when stage1_driver_test_walk(child, rel_path, acc) is {
                    Result.ok(value: _) => { }
                    Result.error(problem: message) => {
                        return Result.error(problem: message)
                    }
                }
            }
        } else if strings.ends_with(entry, "_test.x") then {
            acc.push(Stage1DriverTestRaw(fs_path: child, display: rel_path))
        }
        j += 1
    }
    return Result.ok(value: ())
}

function stage1_driver_test_discover_explicit(path_text: string, cwd: string) -> Result<[Stage1DriverTestRaw], string> {
    if stage1_driver_pkg_has_ellipsis(path_text) then {
        when stage1_driver_pkg_expand_files(path_text, cwd) is {
            Result.error(problem: message) => {
                return Result.error(problem: message)
            }
            Result.ok(value: files) => {
                let mutable out: [Stage1DriverTestRaw] = []
                let mutable i = 0
                while i < files.length() {
                    if stage1_driver_pkg_is_test_file(files[i]) then {
                        out.push(Stage1DriverTestRaw(
                            fs_path: files[i],
                            display: stage1_driver_normalize_slashes(files[i])))
                    }
                    i += 1
                }
                return Result.ok(value: stage1_driver_test_sort_raws(out))
            }
        }
    }
    if not filesystem.exists(path_text) then {
        return Result.error(problem: "path `" + path_text + "` does not exist")
    }
    if filesystem.is_directory(path_text) then {
        let base = stage1_driver_normalize_slashes(path_text)
        let mutable sep = "/"
        if strings.ends_with(base, "/") then {
            sep = ""
        }
        let mutable acc: [Stage1DriverTestRaw] = []
        when stage1_driver_test_walk(path_text, "", acc) is {
            Result.ok(value: _) => { }
            Result.error(problem: message) => {
                return Result.error(problem: message)
            }
        }
        let mutable out: [Stage1DriverTestRaw] = []
        let mutable i = 0
        while i < acc.length() {
            out.push(Stage1DriverTestRaw(
                fs_path: acc[i].fs_path,
                display: base + sep + acc[i].display))
            i += 1
        }
        return Result.ok(value: stage1_driver_test_sort_raws(out))
    }
    if strings.ends_with(path_text, ".x") then {
        let mutable single: [Stage1DriverTestRaw] = []
        single.push(Stage1DriverTestRaw(
            fs_path: path_text,
            display: stage1_driver_normalize_slashes(path_text)))
        return Result.ok(value: single)
    }
    return Result.error(problem: "`" + path_text + "` is not an X source file")
}

function stage1_driver_test_discover(paths: [string], cwd: string) -> Result<[Stage1DriverTestRaw], string> {
    let mutable raw: [Stage1DriverTestRaw] = []
    if paths.length() == 0 then {
        when stage1_driver_test_walk(".", "", raw) is {
            Result.ok(value: _) => { }
            Result.error(problem: message) => {
                return Result.error(problem: message)
            }
        }
    } else {
        let mutable p = 0
        while p < paths.length() {
            when stage1_driver_test_discover_explicit(paths[p], cwd) is {
                Result.ok(value: found) => {
                    let mutable k = 0
                    while k < found.length() {
                        raw.push(found[k])
                        k += 1
                    }
                }
                Result.error(problem: message) => {
                    return Result.error(problem: message)
                }
            }
            p += 1
        }
    }
    let mutable deduped: [Stage1DriverTestRaw] = []
    let mutable seen: [string] = []
    let mutable i = 0
    while i < raw.length() {
        let display = raw[i].display
        let mutable exists = false
        let mutable j = 0
        while j < seen.length() {
            if seen[j] == display then {
                exists = true
            }
            j += 1
        }
        if not exists then {
            seen.push(display)
            deduped.push(raw[i])
        }
        i += 1
    }
    return Result.ok(value: stage1_driver_test_sort_raws(deduped))
}

function stage1_driver_test_make_case(raw: Stage1DriverTestRaw) -> Stage1DriverTestCase {
    let mutable has_module = false
    let mutable module_name = ""
    when filesystem.read_text(raw.fs_path) is {
        Result.ok(value: source) => {
            when stage1_driver_test_module_name_of_source(source) is {
                Option.some(value: name) => {
                    has_module = true
                    module_name = name
                }
                Option.none => { }
            }
        }
        Result.error(problem: _) => { }
    }
    return Stage1DriverTestCase(
        fs_path: raw.fs_path,
        display: raw.display,
        name: stage1_driver_test_name_of_display(raw.display),
        has_module: has_module,
        module_name: module_name)
}

function stage1_driver_test_matches_filter(filter: string, test_case: Stage1DriverTestCase) -> boolean {
    let base = stage1_driver_posix_basename(test_case.display)
    if strings.contains(test_case.name, filter) then {
        return true
    }
    if strings.contains(base, filter) then {
        return true
    }
    if test_case.has_module and strings.contains(test_case.module_name, filter) then {
        return true
    }
    return false
}

// ---------------------------------------------------------------- mod/work helpers
//
// Pure-ish helpers for `x mod init`, `x mod tidy`, `x work init` and
// `x work use`, mirroring compiler/lib/xcli_mod.ml and xcli_work.ml.
// File I/O and exit codes stay in stage1_main.x.

record Stage1DriverModInitArgs {
    target: string,
    has_target: boolean,
    help: boolean,
    error: string,
}

function stage1_driver_parse_mod_init_args(args: [string]) -> Stage1DriverModInitArgs {
    let mutable target = ""
    let mutable has_target = false
    let mutable help = false
    let mutable error = ""
    let mutable i = 0
    while i < args.length() and error == "" and not help {
        let token = args[i]
        if token == "--help" or token == "-h" then {
            help = true
        } else if stage1_driver_cli_is_option(token) then {
            error = "unknown option `" + token + "`"
        } else if not has_target then {
            target = token
            has_target = true
            i += 1
        } else {
            error = "unexpected argument `" + token + "`"
        }
    }
    return Stage1DriverModInitArgs(
        target: target,
        has_target: has_target,
        help: help,
        error: error)
}

record Stage1DriverHelpOnlyArgs {
    help: boolean,
    error: string,
}

// Mirrors Xcli_mod.tidy_main parse: no positional arguments are accepted.
function stage1_driver_parse_mod_tidy_args(args: [string]) -> Stage1DriverHelpOnlyArgs {
    let mutable help = false
    let mutable error = ""
    if args.length() > 0 then {
        let token = args[0]
        if token == "--help" or token == "-h" then {
            help = true
        } else if stage1_driver_cli_is_option(token) then {
            error = "unknown option `" + token + "`"
        } else {
            error = "unexpected argument `" + token + "`"
        }
    }
    return Stage1DriverHelpOnlyArgs(help: help, error: error)
}

record Stage1DriverWorkDirsArgs {
    dirs: [string],
    help: boolean,
    error: string,
}

// Mirrors Xcli_work.parse_dirs: accepts any number of directory arguments,
// stopping at the first help flag or option error.
function stage1_driver_parse_work_dirs_args(args: [string]) -> Stage1DriverWorkDirsArgs {
    let mutable dirs: [string] = []
    let mutable help = false
    let mutable error = ""
    let mutable i = 0
    while i < args.length() and error == "" and not help {
        let token = args[i]
        if token == "--help" or token == "-h" then {
            help = true
        } else if stage1_driver_cli_is_option(token) then {
            error = "unknown option `" + token + "`"
        } else {
            dirs.push(token)
            i += 1
        }
    }
    return Stage1DriverWorkDirsArgs(dirs: dirs, help: help, error: error)
}

function stage1_driver_mod_load_file(dir: string) -> Result<Stage1DriverManifest, string> {
    let file = path.join([dir, "x.mod"])
    when filesystem.read_text(file) is {
        Result.ok(value: text) => {
            return stage1_driver_mod_parse_string(text, dir)
        }
        Result.error(problem: e) => {
            return Result.error(problem:
                "x.mod: error: cannot read `" + file + "`: " + file + ": " + e.message)
        }
    }
    return Result.error(problem: "unreachable")
}

function stage1_driver_work_render(dirs: [string]) -> string {
    let mutable out = new_string_builder()
    out.append("// x.work \xE2\x80\x94 workspace module list\n")
    if dirs.length() > 0 then {
        out.append("\n")
        let mutable i = 0
        while i < dirs.length() {
            out.append("use ")
            out.append(dirs[i])
            out.append("\n")
            i += 1
        }
    }
    return out.to_string()
}

// Mirrors Xcli_work.check_module_dir; errors are returned without the
// `x.work: ` prefix (callers add context).
function stage1_driver_work_check_module_dir(root: string, raw: string) -> Result<string, string> {
    let resolved = stage1_driver_work_resolve_dir(root, raw)
    if not filesystem.is_directory(resolved) then {
        return Result.error(problem: "module directory `" + raw + "` does not exist")
    }
    if not filesystem.is_file(stage1_driver_join_posix(resolved, "x.mod")) then {
        return Result.error(problem: "module directory `" + raw + "` does not contain x.mod")
    }
    return Result.ok(value: resolved)
}

function stage1_driver_string_list_contains(items: [string], value: string) -> boolean {
    let mutable i = 0
    while i < items.length() {
        if items[i] == value then {
            return true
        }
        i += 1
    }
    return false
}

function stage1_driver_string_list_count(items: [string], value: string) -> integer {
    let mutable total = 0
    let mutable i = 0
    while i < items.length() {
        if items[i] == value then {
            total += 1
        }
        i += 1
    }
    return total
}

// Mirrors Xcli_mod.last_segment: last non-empty `/`-separated component.
function stage1_driver_mod_last_segment(path_text: string) -> string {
    let parts = strings.split(path_text, "/")
    let mutable last = ""
    let mutable found = false
    let mutable i = 0
    while i < parts.length() {
        if parts[i] != "" then {
            last = parts[i]
            found = true
        }
        i += 1
    }
    if found then {
        return last
    }
    return path_text
}

function stage1_driver_mod_walk_stems(dir: string, mutable acc: [string]) {
    let mutable names: [string] = []
    when filesystem.list_directory(dir) is {
        Result.ok(value: entries) => {
            let mutable i = 0
            while i < entries.length() {
                names.push(entries[i].name)
                i += 1
            }
        }
        Result.error(problem: _) => { }
    }
    let mutable j = 0
    while j < names.length() {
        let entry = names[j]
        let child = stage1_driver_join_posix(dir, entry)
        if filesystem.is_directory(child) then {
            stage1_driver_mod_walk_stems(child, acc)
        } else if strings.ends_with(entry, ".x") then {
            acc.push(stage1_driver_strip_x_suffix(entry))
        }
        j += 1
    }
}

// All `.x` basenames (without `.x`) under the standard library root, matching
// Xcli_mod.stdlib_stem_counts (every directory is visited, no skips).
function stage1_driver_mod_stdlib_stems(root: string) -> [string] {
    let mutable acc: [string] = []
    if filesystem.is_directory(root) then {
        stage1_driver_mod_walk_stems(root, acc)
    }
    return acc
}

// Module paths declared by every valid module listed in the nearest x.work
// (searching upward from cwd), mirroring Xcli_work.workspace_roots_from_cwd
// followed by Xcli_mod.workspace_module_paths.
function stage1_driver_mod_workspace_paths(cwd: string) -> [string] {
    let cwd_abs = stage1_driver_absolute_posix_at(cwd, cwd)
    let ancestors = stage1_driver_pkg_ancestors(cwd_abs)
    let mutable found = false
    let mutable work_dir = ""
    let mutable i = 0
    while i < ancestors.length() and not found {
        if filesystem.exists(stage1_driver_join_posix(ancestors[i], "x.work")) then {
            found = true
            work_dir = ancestors[i]
        }
        i += 1
    }
    let mutable paths: [string] = []
    if not found then {
        return paths
    }
    when stage1_driver_work_workspace_roots(work_dir) is {
        Result.error(problem: _) => { }
        Result.ok(value: module_dirs) => {
            let mutable j = 0
            while j < module_dirs.length() {
                when stage1_driver_mod_load_file(module_dirs[j]) is {
                    Result.ok(value: manifest) => {
                        paths.push(manifest.path)
                    }
                    Result.error(problem: _) => { }
                }
                j += 1
            }
        }
    }
    return paths
}

// Mirrors Xcli_mod.unresolved_requires: a require resolves when it matches a
// workspace module path or when its last segment names exactly one stdlib
// module basename.
function stage1_driver_mod_unresolved_requires(manifest: Stage1DriverManifest, workspace_paths: [string], stdlib_stems: [string]) -> [string] {
    let mutable bad: [string] = []
    let mutable i = 0
    while i < manifest.requires.length() {
        let requirement = manifest.requires[i]
        let mutable resolved = false
        if stage1_driver_string_list_contains(workspace_paths, requirement) then {
            resolved = true
        } else {
            let segment = stage1_driver_mod_last_segment(requirement)
            if stage1_driver_string_list_count(stdlib_stems, segment) == 1 then {
                resolved = true
            }
        }
        if not resolved then {
            bad.push(requirement)
        }
        i += 1
    }
    return bad
}

// Counts distinct package directories for a list of relative `.x` paths
// (top-level files belong to `.`), mirroring tidy's Hashtbl length.
function stage1_driver_mod_package_count(rels: [string]) -> integer {
    let mutable dirs: [string] = []
    let mutable i = 0
    while i < rels.length() {
        let rel = rels[i]
        let mutable dir = "."
        when strings.last_index_char(rel, '/') is {
            Option.some(value: index) => {
                dir = rel[from 0 until index]
            }
            Option.none => { }
        }
        if not stage1_driver_string_list_contains(dirs, dir) then {
            dirs.push(dir)
        }
        i += 1
    }
    return dirs.length()
}

// ---------------------------------------------------------------- bench/profile helpers

function stage1_driver_parse_nonnegative_int(raw: string) -> Option<integer> {
    if raw == "" then {
        return Option.none
    }
    let length = raw.length()
    let mutable pos = 0
    if raw[0] == '+' then {
        pos = 1
    }
    if pos >= length then {
        return Option.none
    }
    let mutable value = 0
    while pos < length {
        let code = raw[pos] as integer
        if code < 48 or code > 57 then {
            return Option.none
        }
        if value > 1000000000 then {
            return Option.none
        }
        value = value * 10 + (code - 48)
        pos += 1
    }
    return Option.some(value: value)
}

function stage1_driver_parse_positive_finite_float(raw: string) -> Option<float> {
    let (status, value) = floattext.parse(raw)
    if status == 0 and value > 0.0 and math.is_finite(value) then {
        return Option.some(value: value)
    }
    return Option.none
}

record Stage1DriverBenchArgs {
    input: string,
    has_input: boolean,
    count: integer,
    warmup: integer,
    timeout_seconds: float,
    timeout_text: string,
    cc: string,
    cflags: string,
    opt: string,
    debug: boolean,
    json: boolean,
    help: boolean,
    error: string,
}

// Mirrors Xcli_bench.parse_rest (global options are filtered by the caller).
function stage1_driver_parse_bench_args(args: [string]) -> Stage1DriverBenchArgs {
    let mutable input = ""
    let mutable has_input = false
    let mutable count = 5
    let mutable warmup = 0
    let mutable timeout_seconds = 60.0
    let mutable timeout_text = "60"
    let mutable cc = stage1_driver_env_cc()
    let mutable cflags = stage1_driver_env_raw("X_CFLAGS")
    let mutable opt = "3"
    let mutable debug = false
    let mutable json = false
    let mutable help = false
    let mutable error = ""
    let mutable i = 0
    let mutable running = true
    while i < args.length() and error == "" and not help and running {
        let token = args[i]
        if token == "--help" or token == "-h" then {
            help = true
        } else if token == "--" then {
            if i + 1 < args.length() then {
                error = "unexpected argument `" + args[i + 1] + "`"
            } else {
                running = false
            }
        } else if token == "-n" or token == "--count" then {
            if i + 1 >= args.length() then {
                error = "option `-n`/`--count` requires a value"
            } else {
                let raw = args[i + 1]
                when stage1_driver_parse_positive_int(raw) is {
                    Option.some(value: parsed) => {
                        count = parsed
                        i += 2
                    }
                    Option.none => {
                        error = "invalid count `" + raw + "` (expected a positive integer)"
                    }
                }
            }
        } else if strings.starts_with(token, "--count=") then {
            let raw = token[from 8 until token.length()]
            when stage1_driver_parse_positive_int(raw) is {
                Option.some(value: parsed) => {
                    count = parsed
                    i += 1
                }
                Option.none => {
                    error = "invalid count `" + raw + "` (expected a positive integer)"
                }
            }
        } else if token == "--warmup" then {
            if i + 1 >= args.length() then {
                error = "option `--warmup` requires a value"
            } else {
                let raw = args[i + 1]
                when stage1_driver_parse_nonnegative_int(raw) is {
                    Option.some(value: parsed) => {
                        warmup = parsed
                        i += 2
                    }
                    Option.none => {
                        error = "invalid warmup count `" + raw + "` (expected a non-negative integer)"
                    }
                }
            }
        } else if strings.starts_with(token, "--warmup=") then {
            let raw = token[from 9 until token.length()]
            when stage1_driver_parse_nonnegative_int(raw) is {
                Option.some(value: parsed) => {
                    warmup = parsed
                    i += 1
                }
                Option.none => {
                    error = "invalid warmup count `" + raw + "` (expected a non-negative integer)"
                }
            }
        } else if token == "-timeout" or token == "--timeout" then {
            if i + 1 >= args.length() then {
                error = "option `-timeout` requires a value"
            } else {
                let raw = args[i + 1]
                when stage1_driver_parse_positive_finite_float(raw) is {
                    Option.some(value: seconds) => {
                        timeout_seconds = seconds
                        timeout_text = stage1_driver_format_seconds(seconds)
                        i += 2
                    }
                    Option.none => {
                        error = "invalid timeout `" + raw + "` (expected a positive number of seconds)"
                    }
                }
            }
        } else if strings.starts_with(token, "-timeout=") then {
            let raw = token[from 9 until token.length()]
            when stage1_driver_parse_positive_finite_float(raw) is {
                Option.some(value: seconds) => {
                    timeout_seconds = seconds
                    timeout_text = stage1_driver_format_seconds(seconds)
                    i += 1
                }
                Option.none => {
                    error = "invalid timeout `" + raw + "` (expected a positive number of seconds)"
                }
            }
        } else if strings.starts_with(token, "--timeout=") then {
            let raw = token[from 10 until token.length()]
            when stage1_driver_parse_positive_finite_float(raw) is {
                Option.some(value: seconds) => {
                    timeout_seconds = seconds
                    timeout_text = stage1_driver_format_seconds(seconds)
                    i += 1
                }
                Option.none => {
                    error = "invalid timeout `" + raw + "` (expected a positive number of seconds)"
                }
            }
        } else if token == "--cc" then {
            if i + 1 >= args.length() then {
                error = "option `--cc` requires a value"
            } else {
                cc = args[i + 1]
                i += 2
            }
        } else if token == "--cflags" then {
            if i + 1 >= args.length() then {
                error = "option `--cflags` requires a value"
            } else {
                cflags = args[i + 1]
                i += 2
            }
        } else if token == "-O" or token == "--opt" then {
            if i + 1 >= args.length() then {
                error = "option `-O`/`--opt` requires a value"
            } else {
                let value = args[i + 1]
                if stage1_driver_opt_level_valid(value) then {
                    opt = value
                    i += 2
                } else {
                    error = stage1_driver_opt_level_error(value)
                }
            }
        } else if token.length() > 2 and strings.starts_with(token, "-O") then {
            let value = token[from 2 until token.length()]
            if stage1_driver_opt_level_valid(value) then {
                opt = value
                i += 1
            } else {
                error = stage1_driver_opt_level_error(value)
            }
        } else if strings.starts_with(token, "--opt=") then {
            let value = token[from 6 until token.length()]
            if stage1_driver_opt_level_valid(value) then {
                opt = value
                i += 1
            } else {
                error = stage1_driver_opt_level_error(value)
            }
        } else if token == "-g" or token == "--debug" then {
            debug = true
            i += 1
        } else if token == "--release" then {
            opt = "3"
            i += 1
        } else if token == "--json" then {
            json = true
            i += 1
        } else if stage1_driver_cli_is_option(token) then {
            error = "unknown option `" + token + "`"
        } else if not has_input then {
            input = token
            has_input = true
            i += 1
        } else {
            error = "unexpected argument `" + token + "`"
        }
    }
    return Stage1DriverBenchArgs(
        input: input,
        has_input: has_input,
        count: count,
        warmup: warmup,
        timeout_seconds: timeout_seconds,
        timeout_text: timeout_text,
        cc: cc,
        cflags: cflags,
        opt: opt,
        debug: debug,
        json: json,
        help: help,
        error: error)
}

record Stage1DriverProfileArgs {
    input: string,
    has_input: boolean,
    cc: string,
    cflags: string,
    opt: string,
    debug: boolean,
    json: boolean,
    help: boolean,
    error: string,
}

// Mirrors Xcli_profile.parse_rest (global options are filtered by the caller).
function stage1_driver_parse_profile_args(args: [string]) -> Stage1DriverProfileArgs {
    let mutable input = ""
    let mutable has_input = false
    let mutable cc = stage1_driver_env_cc()
    let mutable cflags = stage1_driver_env_raw("X_CFLAGS")
    let mutable opt = "3"
    let mutable debug = false
    let mutable json = false
    let mutable help = false
    let mutable error = ""
    let mutable i = 0
    let mutable running = true
    while i < args.length() and error == "" and not help and running {
        let token = args[i]
        if token == "--help" or token == "-h" then {
            help = true
        } else if token == "--" then {
            if i + 1 < args.length() then {
                error = "unexpected argument `" + args[i + 1] + "`"
            } else {
                running = false
            }
        } else if token == "--cc" then {
            if i + 1 >= args.length() then {
                error = "option `--cc` requires a value"
            } else {
                cc = args[i + 1]
                i += 2
            }
        } else if token == "--cflags" then {
            if i + 1 >= args.length() then {
                error = "option `--cflags` requires a value"
            } else {
                cflags = args[i + 1]
                i += 2
            }
        } else if token == "-O" or token == "--opt" then {
            if i + 1 >= args.length() then {
                error = "option `-O`/`--opt` requires a value"
            } else {
                let value = args[i + 1]
                if stage1_driver_opt_level_valid(value) then {
                    opt = value
                    i += 2
                } else {
                    error = stage1_driver_opt_level_error(value)
                }
            }
        } else if token.length() > 2 and strings.starts_with(token, "-O") then {
            let value = token[from 2 until token.length()]
            if stage1_driver_opt_level_valid(value) then {
                opt = value
                i += 1
            } else {
                error = stage1_driver_opt_level_error(value)
            }
        } else if strings.starts_with(token, "--opt=") then {
            let value = token[from 6 until token.length()]
            if stage1_driver_opt_level_valid(value) then {
                opt = value
                i += 1
            } else {
                error = stage1_driver_opt_level_error(value)
            }
        } else if token == "-g" or token == "--debug" then {
            debug = true
            i += 1
        } else if token == "--release" then {
            opt = "3"
            i += 1
        } else if token == "--json" then {
            json = true
            i += 1
        } else if stage1_driver_cli_is_option(token) then {
            error = "unknown option `" + token + "`"
        } else if not has_input then {
            input = token
            has_input = true
            i += 1
        } else {
            error = "unexpected argument `" + token + "`"
        }
    }
    return Stage1DriverProfileArgs(
        input: input,
        has_input: has_input,
        cc: cc,
        cflags: cflags,
        opt: opt,
        debug: debug,
        json: json,
        help: help,
        error: error)
}

// Formats an integer count of 0.1 ms units as "%.1f" (duration milliseconds).
function stage1_driver_format_tenths(tenths: integer) -> string {
    let mutable value = tenths
    if value < 0 then {
        value = 0
    }
    let whole = value / 10
    let frac = value % 10
    return string(whole) + "." + string(frac)
}

// Mirrors Xcli_json.float_json: non-finite values become "0.0", otherwise
// one-decimal fixed formatting.
function stage1_driver_float_json(value: float) -> string {
    if not math.is_finite(value) then {
        return "0.0"
    }
    return floattext.fixed(value, 1)
}

function stage1_driver_json_failure(file: string, error: string) -> string {
    let mutable out = new_string_builder()
    out.append("{{\"ok\":false,\"file\":\"")
    out.append(stage1_driver_json_escape(file))
    out.append("\",\"error\":\"")
    out.append(stage1_driver_json_escape(error))
    out.append("\"}}\n")
    return out.to_string()
}

// Converts a monotonic nanosecond delta to tenths of a millisecond, rounding
// half up like Xcli_bench/Xcli_profile `tenths_of_seconds`.
function stage1_driver_tenths_from_ns(elapsed_ns: integer) -> integer {
    if elapsed_ns <= 0 then {
        return 0
    }
    let seconds = (elapsed_ns as float) / 1000000000.0
    let rounded = (math.floor((seconds * 10000.0) + 0.5)) as integer
    if rounded < 0 then {
        return 0
    }
    return rounded
}

// Returns (min, mean, median) for a non-empty list of millisecond values.
function stage1_driver_bench_stats(values: [float]) -> (float, float, float) {
    let mutable sorted: [float] = []
    let mutable i = 0
    while i < values.length() {
        let item = values[i]
        let mutable j = sorted.length()
        sorted.push(item)
        while j > 0 and item < sorted[j - 1] {
            sorted[j] = sorted[j - 1]
            j -= 1
        }
        sorted[j] = item
        i += 1
    }
    let n = sorted.length()
    if n == 0 then {
        return (0.0, 0.0, 0.0)
    }
    let min_v = sorted[0]
    let mutable sum = 0.0
    let mutable k = 0
    while k < n {
        sum = sum + sorted[k]
        k += 1
    }
    let mean_v = sum / (n as float)
    let mutable median_v = sorted[n / 2]
    if n % 2 == 0 then {
        median_v = (sorted[(n / 2) - 1] + sorted[n / 2]) / 2.0
    }
    return (min_v, mean_v, median_v)
}

function stage1_driver_bench_render_json(file: string, count: integer, values: [float], min_v: float, mean_v: float, median_v: float) -> string {
    let mutable out = new_string_builder()
    out.append("{{\"ok\":true,\"file\":\"")
    out.append(stage1_driver_json_escape(file))
    out.append("\",\"runs\":")
    out.append(string(count))
    out.append(",\"durations_ms\":[")
    let mutable i = 0
    while i < values.length() {
        if i > 0 then {
            out.append(",")
        }
        out.append(stage1_driver_float_json(values[i]))
        i += 1
    }
    out.append("],\"min_ms\":")
    out.append(stage1_driver_float_json(min_v))
    out.append(",\"mean_ms\":")
    out.append(stage1_driver_float_json(mean_v))
    out.append(",\"median_ms\":")
    out.append(stage1_driver_float_json(median_v))
    out.append("}}\n")
    return out.to_string()
}

function stage1_driver_bench_render_human(file: string, count: integer, values: [float], min_v: float, mean_v: float, median_v: float, verbose: boolean) -> string {
    let mutable out = new_string_builder()
    out.append("bench ")
    out.append(file)
    out.append(" n=")
    out.append(string(count))
    out.append(" min=")
    out.append(stage1_driver_float_json(min_v))
    out.append("ms mean=")
    out.append(stage1_driver_float_json(mean_v))
    out.append("ms median=")
    out.append(stage1_driver_float_json(median_v))
    out.append("ms\n")
    if verbose then {
        let mutable i = 0
        while i < values.length() {
            out.append("run ")
            out.append(string(i + 1))
            out.append(": ")
            out.append(stage1_driver_float_json(values[i]))
            out.append("ms\n")
            i += 1
        }
    }
    return out.to_string()
}

function stage1_driver_profile_render_json(file: string, lower_t: integer, codegen_t: integer, cc_t: integer, run_t: integer, total_t: integer) -> string {
    let mutable out = new_string_builder()
    out.append("{{\"ok\":true,\"file\":\"")
    out.append(stage1_driver_json_escape(file))
    out.append("\",\"lower_ms\":")
    out.append(stage1_driver_format_tenths(lower_t))
    out.append(",\"codegen_ms\":")
    out.append(stage1_driver_format_tenths(codegen_t))
    out.append(",\"cc_ms\":")
    out.append(stage1_driver_format_tenths(cc_t))
    out.append(",\"run_ms\":")
    out.append(stage1_driver_format_tenths(run_t))
    out.append(",\"total_ms\":")
    out.append(stage1_driver_format_tenths(total_t))
    out.append("}}\n")
    return out.to_string()
}

function stage1_driver_profile_render_human(lower_t: integer, codegen_t: integer, cc_t: integer, run_t: integer, total_t: integer) -> string {
    let mutable out = new_string_builder()
    out.append("lower: ")
    out.append(stage1_driver_format_tenths(lower_t))
    out.append("ms\ncodegen: ")
    out.append(stage1_driver_format_tenths(codegen_t))
    out.append("ms\ncc: ")
    out.append(stage1_driver_format_tenths(cc_t))
    out.append("ms\nrun: ")
    out.append(stage1_driver_format_tenths(run_t))
    out.append("ms\ntotal: ")
    out.append(stage1_driver_format_tenths(total_t))
    out.append("ms\n")
    return out.to_string()
}

// ---------------------------------------------------------------- vet helpers
//
// Pure helpers for `x vet`, mirroring compiler/lib/xcli_vet.ml: option
// parsing, the conservative AST checks (mixed-precedence chains, nested
// comparisons, unreachable statements) and the source-offset
// parenthesization heuristic. File I/O and exit codes stay in stage1_main.x.

record Stage1DriverVetArgs {
    files: [string],
    json: boolean,
    help: boolean,
    error: string,
}

function stage1_driver_parse_vet_args(args: [string]) -> Stage1DriverVetArgs {
    let mutable files: [string] = []
    let mutable json = false
    let mutable help = false
    let mutable error = ""
    let mutable chdir_used = false
    let mutable seen_command_arg = false
    let mutable i = 0
    while i < args.length() and error == "" and not help {
        let token = args[i]
        if token == "-h" or token == "--help" then {
            help = true
        } else if token == "-C" then {
            let chdir_step = stage1_driver_parse_chdir_step(args, i, chdir_used, seen_command_arg)
            if chdir_step.error != "" then {
                error = chdir_step.error
            } else if chdir_step.consumed > 0 then {
                chdir_used = true
                seen_command_arg = true
                i += chdir_step.consumed
            } else {
                error = "option `-C` requires a value"
            }
        } else if token == "--json" then {
            seen_command_arg = true
            json = true
            i += 1
        } else if token == "--message-format" then {
            seen_command_arg = true
            if i + 1 >= args.length() then {
                error = "option `--message-format` requires a value"
            } else {
                let value = args[i + 1]
                if value == "json" then {
                    json = true
                    i += 2
                } else {
                    error = stage1_driver_message_format_error(value)
                }
            }
        } else if strings.starts_with(token, "--message-format=") then {
            seen_command_arg = true
            when strings.cut_prefix(token, "--message-format=") is {
                Option.some(value: value) => {
                    if value == "json" then {
                        json = true
                        i += 1
                    } else {
                        error = stage1_driver_message_format_error(value)
                    }
                }
                Option.none => {
                    i += 1
                }
            }
        } else if stage1_driver_cli_is_option(token) then {
            error = "unknown option `" + token + "`"
        } else {
            seen_command_arg = true
            files.push(token)
            i += 1
        }
    }
    return Stage1DriverVetArgs(files: files, json: json, help: help, error: error)
}

function stage1_driver_vet_is_cmp(op: string) -> boolean {
    return op == "==" or op == "!=" or op == "<" or op == "<=" or op == ">" or op == ">=" or op == "in"
}

function stage1_driver_vet_is_rel(op: string) -> boolean {
    return op == "<" or op == "<=" or op == ">" or op == ">="
}

function stage1_driver_vet_is_bit(op: string) -> boolean {
    return op == "&" or op == "^" or op == "|"
}

function stage1_driver_vet_is_shift(op: string) -> boolean {
    return op == "<<" or op == ">>"
}

function stage1_driver_vet_is_add(op: string) -> boolean {
    return op == "+" or op == "-"
}

function stage1_driver_vet_mixed_warning(parent: string, child: string) -> Option<string> {
    if (stage1_driver_vet_is_shift(parent) and stage1_driver_vet_is_add(child)) or (stage1_driver_vet_is_add(parent) and stage1_driver_vet_is_shift(child)) then {
        return Option.some(value: "mixed `<<`/`>>` and `+`/`-` without parentheses; `+`/`-` bind tighter than shifts in X; add parentheses to make the grouping explicit")
    } else if (stage1_driver_vet_is_bit(parent) and stage1_driver_vet_is_shift(child)) or (stage1_driver_vet_is_shift(parent) and stage1_driver_vet_is_bit(child)) then {
        return Option.some(value: "mixed bitwise `&`/`^`/`|` and shift `<<`/`>>` without parentheses; shifts bind tighter than bitwise operators in X; add parentheses to make the grouping explicit")
    } else if (stage1_driver_vet_is_cmp(parent) and stage1_driver_vet_is_bit(child)) or (stage1_driver_vet_is_bit(parent) and stage1_driver_vet_is_cmp(child)) then {
        return Option.some(value: "mixed comparison and bitwise `&`/`^`/`|` without parentheses; bitwise operators bind tighter than comparisons in X (unlike C); add parentheses to make the grouping explicit")
    } else if (parent == "and" and child == "or") or (parent == "or" and child == "and") then {
        return Option.some(value: "mixed `and` and `or` without parentheses; `and` binds tighter than `or`; add parentheses to make the grouping explicit")
    }
    return Option.none
}

function stage1_driver_vet_byte(data: Bytes, index: integer) -> integer {
    when bytes.get(data, index) is {
        Option.some(value: b) => { return b }
        Option.none => { return -1 }
    }
    return -1
}

function stage1_driver_vet_line_starts(data: Bytes) -> [integer] {
    let mutable starts: [integer] = [0]
    let n = bytes.length(data)
    let mutable i = 0
    while i < n {
        if stage1_driver_vet_byte(data, i) == 10 then {
            starts.push(i + 1)
        }
        i += 1
    }
    return starts
}

function stage1_driver_vet_is_space_byte(b: integer) -> boolean {
    return b == 32 or b == 9 or b == 10 or b == 13 or b == 12
}

function stage1_driver_vet_is_parenthesized(data: Bytes, starts: [integer], pos: Stage1AstPos) -> boolean {
    if pos.line < 1 or pos.line > starts.length() then {
        return false
    }
    let idx = starts[pos.line - 1] + (pos.column - 1)
    let len = bytes.length(data)
    let mutable limit = idx
    if len < limit then {
        limit = len
    }
    let mutable i = limit - 1
    while i >= 0 and stage1_driver_vet_is_space_byte(stage1_driver_vet_byte(data, i)) {
        i -= 1
    }
    return i >= 0 and stage1_driver_vet_byte(data, i) == 40
}

function stage1_driver_vet_warn(file: string, mutable diags: [Stage1DriverJsonDiagnostic], pos: Stage1AstPos, message: string) {
    let cls = stage1_driver_xdiag_classify(message, "vet")
    diags.push(Stage1DriverJsonDiagnostic(
        file: file,
        line: pos.line,
        column: pos.column,
        severity: "warning",
        message: message,
        code: cls.code,
        category: cls.category,
        help: cls.help,
        related: stage1_driver_xdiag_related_from_message(file, message)))
}

function stage1_driver_vet_visit_literal(file: string, data: Bytes, starts: [integer], mutable diags: [Stage1DriverJsonDiagnostic], lit: Stage1AstLiteral) {
    when lit is {
        Stage1AstLiteral.string_lit(fragments: frags) => {
            let mutable i = 0
            while i < frags.length() {
                when frags[i] is {
                    Stage1AstStrFrag.str_interp(expr: inner) => {
                        stage1_driver_vet_visit_expr(file, data, starts, diags, inner)
                    }
                    Stage1AstStrFrag.str_lit(text: _) => { }
                }
                i += 1
            }
        }
        _ => { }
    }
}

function stage1_driver_vet_visit_expr(file: string, data: Bytes, starts: [integer], mutable diags: [Stage1DriverJsonDiagnostic], e: Stage1AstExpr) {
    when e.desc is {
        Stage1AstExprDesc.e_lit(lit: lit) => {
            stage1_driver_vet_visit_literal(file, data, starts, diags, lit)
        }
        Stage1AstExprDesc.e_unit => { }
        Stage1AstExprDesc.e_var(name: _) => { }
        Stage1AstExprDesc.e_self => { }
        Stage1AstExprDesc.e_channel_new(elem: _, direction: _) => { }
        Stage1AstExprDesc.e_unary(op: _, operand: inner) => {
            stage1_driver_vet_visit_expr(file, data, starts, diags, inner)
        }
        Stage1AstExprDesc.e_binary(op: op, left: left, right: right) => {
            when left.desc is {
                Stage1AstExprDesc.e_binary(op: lop, left: _, right: _) => {
                    if not stage1_driver_vet_is_parenthesized(data, starts, left.pos) then {
                        when stage1_driver_vet_mixed_warning(op, lop) is {
                            Option.some(value: msg) => {
                                stage1_driver_vet_warn(file, diags, left.pos, msg)
                            }
                            Option.none => { }
                        }
                    }
                }
                _ => { }
            }
            when right.desc is {
                Stage1AstExprDesc.e_binary(op: rop, left: _, right: _) => {
                    if not stage1_driver_vet_is_parenthesized(data, starts, right.pos) then {
                        when stage1_driver_vet_mixed_warning(op, rop) is {
                            Option.some(value: msg) => {
                                stage1_driver_vet_warn(file, diags, right.pos, msg)
                            }
                            Option.none => { }
                        }
                    }
                }
                _ => { }
            }
            if stage1_driver_vet_is_rel(op) then {
                let mutable nested = false
                when left.desc is {
                    Stage1AstExprDesc.e_binary(op: lcop, left: _, right: _) => {
                        if stage1_driver_vet_is_cmp(lcop) then {
                            nested = true
                        }
                    }
                    _ => { }
                }
                when right.desc is {
                    Stage1AstExprDesc.e_binary(op: rcop, left: _, right: _) => {
                        if stage1_driver_vet_is_cmp(rcop) then {
                            nested = true
                        }
                    }
                    _ => { }
                }
                if nested then {
                    stage1_driver_vet_warn(file, diags, e.pos,
                        "comparison operators cannot be chained in X; compare one relation at a time and combine results with `and`")
                }
            }
            stage1_driver_vet_visit_expr(file, data, starts, diags, left)
            stage1_driver_vet_visit_expr(file, data, starts, diags, right)
        }
        Stage1AstExprDesc.e_range(start: left, stop: right, inclusive: _) => {
            stage1_driver_vet_visit_expr(file, data, starts, diags, left)
            stage1_driver_vet_visit_expr(file, data, starts, diags, right)
        }
        Stage1AstExprDesc.e_is(value: inner, ty: _) => {
            stage1_driver_vet_visit_expr(file, data, starts, diags, inner)
        }
        Stage1AstExprDesc.e_as(value: inner, ty: _) => {
            stage1_driver_vet_visit_expr(file, data, starts, diags, inner)
        }
        Stage1AstExprDesc.e_member(receiver: recv, name: _) => {
            stage1_driver_vet_visit_expr(file, data, starts, diags, recv)
        }
        Stage1AstExprDesc.e_call(callee: fn, args: args) => {
            stage1_driver_vet_visit_expr(file, data, starts, diags, fn)
            let mutable i = 0
            while i < args.length() {
                stage1_driver_vet_visit_expr(file, data, starts, diags, args[i].arg_value)
                i += 1
            }
        }
        Stage1AstExprDesc.e_method_call(receiver: recv, name: _, args: args) => {
            stage1_driver_vet_visit_expr(file, data, starts, diags, recv)
            let mutable i = 0
            while i < args.length() {
                stage1_driver_vet_visit_expr(file, data, starts, diags, args[i].arg_value)
                i += 1
            }
        }
        Stage1AstExprDesc.e_index(target: target, index: idx) => {
            stage1_driver_vet_visit_expr(file, data, starts, diags, target)
            stage1_driver_vet_visit_expr(file, data, starts, diags, idx)
        }
        Stage1AstExprDesc.e_slice(target: target, start_kind: sk, stop_kind: st) => {
            stage1_driver_vet_visit_expr(file, data, starts, diags, target)
            when sk is {
                Stage1AstSliceStart.slice_start_from(value: inner) => {
                    stage1_driver_vet_visit_expr(file, data, starts, diags, inner)
                }
                Stage1AstSliceStart.slice_start_omitted => { }
            }
            when st is {
                Stage1AstSliceStop.slice_stop_until(value: inner) => {
                    stage1_driver_vet_visit_expr(file, data, starts, diags, inner)
                }
                Stage1AstSliceStop.slice_stop_through(value: inner) => {
                    stage1_driver_vet_visit_expr(file, data, starts, diags, inner)
                }
                Stage1AstSliceStop.slice_stop_omitted => { }
            }
        }
        Stage1AstExprDesc.e_list(items: items) => {
            let mutable i = 0
            while i < items.length() {
                stage1_driver_vet_visit_expr(file, data, starts, diags, items[i])
                i += 1
            }
        }
        Stage1AstExprDesc.e_tuple(items: items) => {
            let mutable i = 0
            while i < items.length() {
                stage1_driver_vet_visit_expr(file, data, starts, diags, items[i])
                i += 1
            }
        }
        Stage1AstExprDesc.e_map(entries: entries) => {
            let mutable i = 0
            while i < entries.length() {
                stage1_driver_vet_visit_expr(file, data, starts, diags, entries[i].map_key)
                stage1_driver_vet_visit_expr(file, data, starts, diags, entries[i].map_value)
                i += 1
            }
        }
        Stage1AstExprDesc.e_anon_func(value: fd) => {
            stage1_driver_vet_visit_func(file, data, starts, diags, fd)
        }
        Stage1AstExprDesc.e_inline_asm(value: ia) => {
            let mutable i = 0
            while i < ia.ia_outputs.length() {
                stage1_driver_vet_visit_expr(file, data, starts, diags, ia.ia_outputs[i].ao_expr)
                i += 1
            }
            i = 0
            while i < ia.ia_inputs.length() {
                stage1_driver_vet_visit_expr(file, data, starts, diags, ia.ia_inputs[i].ao_expr)
                i += 1
            }
        }
    }
}

function stage1_driver_vet_visit_func(file: string, data: Bytes, starts: [integer], mutable diags: [Stage1DriverJsonDiagnostic], fd: Stage1AstFuncDecl) {
    let mutable i = 0
    while i < fd.fparams.length() {
        when fd.fparams[i].pdefault is {
            Option.some(value: e) => {
                stage1_driver_vet_visit_expr(file, data, starts, diags, e)
            }
            Option.none => { }
        }
        i += 1
    }
    stage1_driver_vet_check_block(file, data, starts, diags, fd.fbody)
}

function stage1_driver_vet_visit_stmt(file: string, data: Bytes, starts: [integer], mutable diags: [Stage1DriverJsonDiagnostic], stmt: Stage1AstStmt) {
    when stmt.desc is {
        Stage1AstStmtDesc.s_let(is_mutable: _, binding: _, ty: _, value: value) => {
            stage1_driver_vet_visit_expr(file, data, starts, diags, value)
        }
        Stage1AstStmtDesc.s_assign(target: target, op: _, value: value) => {
            stage1_driver_vet_visit_expr(file, data, starts, diags, target)
            stage1_driver_vet_visit_expr(file, data, starts, diags, value)
        }
        Stage1AstStmtDesc.s_if(cond: cond, then_block: then_block, else_block: else_block) => {
            stage1_driver_vet_visit_expr(file, data, starts, diags, cond)
            stage1_driver_vet_check_block(file, data, starts, diags, then_block)
            when else_block is {
                Option.some(value: block) => {
                    stage1_driver_vet_check_block(file, data, starts, diags, block)
                }
                Option.none => { }
            }
        }
        Stage1AstStmtDesc.s_while(cond: cond, body: body) => {
            stage1_driver_vet_visit_expr(file, data, starts, diags, cond)
            stage1_driver_vet_check_block(file, data, starts, diags, body)
        }
        Stage1AstStmtDesc.s_loop(body: body) => {
            stage1_driver_vet_check_block(file, data, starts, diags, body)
        }
        Stage1AstStmtDesc.s_labeled(label: _, inner: inner) => {
            stage1_driver_vet_visit_stmt(file, data, starts, diags, inner)
        }
        Stage1AstStmtDesc.s_for(bindings: _, iterable: iterable, body: body) => {
            stage1_driver_vet_visit_expr(file, data, starts, diags, iterable)
            stage1_driver_vet_check_block(file, data, starts, diags, body)
        }
        Stage1AstStmtDesc.s_when(subject: subject, arms: arms) => {
            stage1_driver_vet_visit_expr(file, data, starts, diags, subject)
            let mutable i = 0
            while i < arms.length() {
                when arms[i].arm_guard is {
                    Option.some(value: guard_expr) => {
                        stage1_driver_vet_visit_expr(file, data, starts, diags, guard_expr)
                    }
                    Option.none => { }
                }
                stage1_driver_vet_check_block(file, data, starts, diags, arms[i].arm_body)
                i += 1
            }
        }
        Stage1AstStmtDesc.s_break(label: _) => { }
        Stage1AstStmtDesc.s_continue(label: _) => { }
        Stage1AstStmtDesc.s_return(value: value_opt) => {
            when value_opt is {
                Option.some(value: value) => {
                    stage1_driver_vet_visit_expr(file, data, starts, diags, value)
                }
                Option.none => { }
            }
        }
        Stage1AstStmtDesc.s_throw(value: value) => {
            stage1_driver_vet_visit_expr(file, data, starts, diags, value)
        }
        Stage1AstStmtDesc.s_try(body: body, catches: catches, finally_block: fin) => {
            stage1_driver_vet_check_block(file, data, starts, diags, body)
            let mutable i = 0
            while i < catches.length() {
                stage1_driver_vet_check_block(file, data, starts, diags, catches[i].catch_body)
                i += 1
            }
            when fin is {
                Option.some(value: block) => {
                    stage1_driver_vet_check_block(file, data, starts, diags, block)
                }
                Option.none => { }
            }
        }
        Stage1AstStmtDesc.s_concurrently(body: body) => {
            stage1_driver_vet_check_block(file, data, starts, diags, body)
        }
        Stage1AstStmtDesc.s_wait_any(clauses: clauses) => {
            let mutable i = 0
            while i < clauses.length() {
                stage1_driver_vet_visit_expr(file, data, starts, diags, clauses[i].wait_expr)
                stage1_driver_vet_check_block(file, data, starts, diags, clauses[i].wait_body)
                i += 1
            }
        }
        Stage1AstStmtDesc.s_expr(value: value) => {
            stage1_driver_vet_visit_expr(file, data, starts, diags, value)
        }
    }
}

function stage1_driver_vet_check_block(file: string, data: Bytes, starts: [integer], mutable diags: [Stage1DriverJsonDiagnostic], block: [Stage1AstStmt]) {
    let mutable term_kind = ""
    let mutable reported = false
    let mutable i = 0
    while i < block.length() {
        let stmt = block[i]
        if term_kind != "" and not reported then {
            stage1_driver_vet_warn(file, diags, stmt.pos, "unreachable statement after `" + term_kind + "`")
            reported = true
        }
        stage1_driver_vet_visit_stmt(file, data, starts, diags, stmt)
        if term_kind == "" then {
            when stmt.desc is {
                Stage1AstStmtDesc.s_return(value: _) => { term_kind = "return" }
                Stage1AstStmtDesc.s_throw(value: _) => { term_kind = "throw" }
                Stage1AstStmtDesc.s_break(label: _) => { term_kind = "break" }
                Stage1AstStmtDesc.s_continue(label: _) => { term_kind = "continue" }
                _ => { }
            }
        }
        i += 1
    }
}

function stage1_driver_vet_visit_decl(file: string, data: Bytes, starts: [integer], mutable diags: [Stage1DriverJsonDiagnostic], decl: Stage1AstDecl) {
    when decl is {
        Stage1AstDecl.d_function(value: fd) => {
            stage1_driver_vet_visit_func(file, data, starts, diags, fd)
        }
        Stage1AstDecl.d_record(value: rd) => {
            let mutable i = 0
            while i < rd.rec_methods.length() {
                stage1_driver_vet_visit_func(file, data, starts, diags, rd.rec_methods[i])
                i += 1
            }
        }
        Stage1AstDecl.d_interface(value: idf) => {
            let mutable i = 0
            while i < idf.iface_methods.length() {
                let entry = idf.iface_methods[i]
                let (method_decl, _mpos) = entry
                stage1_driver_vet_visit_func(file, data, starts, diags, method_decl)
                i += 1
            }
        }
        Stage1AstDecl.d_choice(value: _) => { }
        Stage1AstDecl.d_newtype(name: _, type_params: _, ty: _, pos: _) => { }
        Stage1AstDecl.d_alias(name: _, type_params: _, ty: _, pos: _) => { }
        Stage1AstDecl.d_constant(name: _, ty: _, value: value, pos: _) => {
            stage1_driver_vet_visit_expr(file, data, starts, diags, value)
        }
        Stage1AstDecl.d_module(name: _, pos: _) => { }
        Stage1AstDecl.d_import(path: _, alias_name: _, pos: _) => { }
        Stage1AstDecl.d_global_asm(template: _, pos: _) => { }
    }
}

function stage1_driver_vet_diag_before(a: Stage1DriverJsonDiagnostic, b: Stage1DriverJsonDiagnostic) -> boolean {
    if a.line != b.line then {
        return a.line < b.line
    }
    return a.column < b.column
}

// Mirrors OCaml List.stable_sort by (line, column): insertion sort moves a
// value only past strictly smaller keys, preserving encounter order on ties.
function stage1_driver_vet_sort_diags(items: [Stage1DriverJsonDiagnostic]) -> [Stage1DriverJsonDiagnostic] {
    let mutable copy: [Stage1DriverJsonDiagnostic] = []
    let mutable i = 0
    while i < items.length() {
        copy.push(items[i])
        i += 1
    }
    let mutable index = 1
    while index < copy.length() {
        let value = copy[index]
        let mutable cursor = index
        while cursor > 0 and stage1_driver_vet_diag_before(value, copy[cursor - 1]) {
            copy[cursor] = copy[cursor - 1]
            cursor -= 1
        }
        copy[cursor] = value
        index += 1
    }
    return copy
}

function stage1_driver_vet_collect(file: string, source: string, program: Stage1AstProgram) -> [Stage1DriverJsonDiagnostic] {
    let data = bytes.from_string(source)
    let starts = stage1_driver_vet_line_starts(data)
    let mutable diags: [Stage1DriverJsonDiagnostic] = []
    let mutable i = 0
    while i < program.declarations.length() {
        stage1_driver_vet_visit_decl(file, data, starts, diags, program.declarations[i])
        i += 1
    }
    return stage1_driver_vet_sort_diags(diags)
}

record Stage1DriverVetResult {
    had_problem: boolean,
    diagnostics: [Stage1DriverJsonDiagnostic],
    has_parse_error: boolean,
    error_text: string,
}

function stage1_driver_vet_source(file: string, source: string) -> Stage1DriverVetResult {
    when stage1_parser_parse(source) is {
        Result.ok(value: program) => {
            let ds = stage1_driver_vet_collect(file, source, program)
            let mutable had = false
            if ds.length() > 0 then {
                had = true
            }
            return Stage1DriverVetResult(
                had_problem: had,
                diagnostics: ds,
                has_parse_error: false,
                error_text: "")
        }
        Result.error(problem: e) => {
            let mutable ds: [Stage1DriverJsonDiagnostic] = []
            ds.push(stage1_driver_json_error_diag_phase(file, e.line, e.column, e.message, "parse"))
            let err = stage1_driver_error_phase(e.message, e.line, e.column, "parse")
            return Stage1DriverVetResult(
                had_problem: true,
                diagnostics: ds,
                has_parse_error: true,
                error_text: stage1_driver_format_error(file, source, err))
        }
    }
    return Stage1DriverVetResult(
        had_problem: false,
        diagnostics: [],
        has_parse_error: false,
        error_text: "")
}

// Mirrors xcli_test.ml `vet_check`: parse + collect_program_diags, rendered
// as one `vet: ...` message (parse error uses `vet: file:line:col: error: msg`).
function stage1_driver_test_vet_check(display: string, source: string) -> Option<string> {
    when stage1_parser_parse(source) is {
        Result.ok(value: program) => {
            let ds = stage1_driver_vet_collect(display, source, program)
            if ds.length() == 0 then {
                return Option.none
            }
            let mutable out = new_string_builder()
            out.append("vet: ")
            let mutable i = 0
            while i < ds.length() {
                if i > 0 then {
                    out.append("\n")
                }
                let d = ds[i]
                out.append(d.file)
                out.append(":")
                out.append(string(d.line))
                out.append(":")
                out.append(string(d.column))
                out.append(": ")
                out.append(d.severity)
                out.append(": ")
                out.append(d.message)
                i += 1
            }
            return Option.some(value: out.to_string())
        }
        Result.error(problem: e) => {
            return Option.some(value: "vet: " + display + ":" + string(e.line) + ":" + string(e.column) + ": error: " + e.message)
        }
    }
    return Option.none
}

// ---------------------------------------------------------------- doc helpers
//
// Pure helpers for `x doc`, mirroring compiler/lib/xcli_doc.ml: option
// parsing, AST signature rendering, doc-comment extraction and Markdown
// assembly. File I/O and exit codes stay in stage1_main.x. Inline assembly
// is not modelled by the stage1 parser (see README); such files fail to parse
// here rather than producing a signature.

record Stage1DriverDocArgs {
    target: string,
    has_target: boolean,
    output: string,
    has_output: boolean,
    all: boolean,
    help: boolean,
    error: string,
}

function stage1_driver_parse_doc_args(args: [string]) -> Stage1DriverDocArgs {
    let mutable target = ""
    let mutable has_target = false
    let mutable output = ""
    let mutable has_output = false
    let mutable is_all = false
    let mutable help = false
    let mutable error = ""
    let mutable i = 0
    while i < args.length() and error == "" and not help {
        let token = args[i]
        if token == "--help" or token == "-h" then {
            help = true
        } else if token == "--all" then {
            is_all = true
            i += 1
        } else if token == "-o" then {
            if i + 1 >= args.length() then {
                error = "option `-o` requires a value"
            } else {
                output = args[i + 1]
                has_output = true
                i += 2
            }
        } else if stage1_driver_cli_is_option(token) then {
            error = "unknown option `" + token + "`"
        } else if not has_target then {
            target = token
            has_target = true
            i += 1
        } else {
            error = "unexpected argument `" + token + "`"
        }
    }
    return Stage1DriverDocArgs(
        target: target,
        has_target: has_target,
        output: output,
        has_output: has_output,
        all: is_all,
        help: help,
        error: error)
}

choice Stage1DriverDocResult {
    doc_ok(markdown: string),
    doc_parse_failed(error_text: string),
}

function stage1_driver_doc_join_strings(items: [string], separator: string) -> string {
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

function stage1_driver_doc_is_trim_char(ch: character) -> boolean {
    let code = ch as integer
    return code == 32 or code == 12 or code == 10 or code == 13 or code == 9
}

// Mirrors OCaml String.trim (ASCII whitespace only, unlike strings.trim).
function stage1_driver_doc_trim(text: string) -> string {
    let length = text.length()
    let mutable start = 0
    while start < length and stage1_driver_doc_is_trim_char(text[start]) {
        start += 1
    }
    let mutable stop = length
    while stop > start and stage1_driver_doc_is_trim_char(text[stop - 1]) {
        stop -= 1
    }
    if start >= stop then {
        return ""
    }
    return text[from start until stop]
}

function stage1_driver_doc_escape_string(text: string) -> string {
    let mutable out = new_string_builder()
    let mutable i = 0
    while i < text.length() {
        let code = text[i] as integer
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
        } else {
            out.append_char(text[i])
        }
        i += 1
    }
    return out.to_string()
}

// Uppercase hexadecimal without leading zeros, matching Printf "%X".
function stage1_driver_doc_hex_upper(value: integer) -> string {
    if value == 0 then {
        return "0"
    }
    let digits = "0123456789ABCDEF"
    let mutable stack: [character] = []
    let mutable v = value
    while v > 0 {
        stack.push(digits[v % 16])
        v = v / 16
    }
    let mutable out = new_string_builder()
    let mutable i = stack.length() - 1
    while i >= 0 {
        out.append_char(stack[i])
        i -= 1
    }
    return out.to_string()
}

function stage1_driver_doc_char_text(code: integer) -> string {
    let mutable out = new_string_builder()
    out.append_char('\'')
    if code >= 32 and code < 127 then {
        out.append_char(code as character)
    } else {
        out.append_char('\\')
        out.append_char('u')
        out.append_char('{')
        out.append(stage1_driver_doc_hex_upper(code))
        out.append_char('}')
    }
    out.append_char('\'')
    return out.to_string()
}

// Mirrors Printf.sprintf "%g" for float literals (non-negative values come
// from the lexer; negative values only arise through unary minus text).
function stage1_driver_doc_float_text(value: float) -> string {
    if value > 0.0 then {
        return stage1_driver_format_seconds(value)
    }
    if value == 0.0 then {
        return "0"
    }
    return "-" + stage1_driver_format_seconds(0.0 - value)
}

function stage1_driver_doc_string_lit_text(fragments: [Stage1AstStrFrag]) -> string {
    let mutable out = new_string_builder()
    out.append_char('"')
    let mutable i = 0
    while i < fragments.length() {
        when fragments[i] is {
            Stage1AstStrFrag.str_lit(text: text) => {
                out.append(stage1_driver_doc_escape_string(text))
            }
            Stage1AstStrFrag.str_interp(expr: inner) => {
                out.append_char('{')
                out.append(stage1_driver_doc_expr_text(inner))
                out.append_char('}')
            }
        }
        i += 1
    }
    out.append_char('"')
    return out.to_string()
}

function stage1_driver_doc_literal_text(lit: Stage1AstLiteral) -> string {
    when lit is {
        Stage1AstLiteral.int_lit(value: v) => { return string(v) }
        Stage1AstLiteral.float_lit(value: v) => { return stage1_driver_doc_float_text(v) }
        Stage1AstLiteral.bool_lit(value: b) => {
            if b then {
                return "true"
            }
            return "false"
        }
        Stage1AstLiteral.char_lit(value: c) => { return stage1_driver_doc_char_text(c) }
        Stage1AstLiteral.string_lit(fragments: frags) => { return stage1_driver_doc_string_lit_text(frags) }
        Stage1AstLiteral.raw_string_lit(value: s) => { return "`" + s + "`" }
        Stage1AstLiteral.none_lit => { return "none" }
    }
    return "?"
}

function stage1_driver_doc_args_text(args: [Stage1AstCallArg]) -> string {
    let mutable out = new_string_builder()
    let mutable i = 0
    while i < args.length() {
        if i > 0 then {
            out.append(", ")
        }
        let a = args[i]
        when a.arg_name is {
            Option.some(value: n) => {
                out.append(n)
                out.append(": ")
            }
            Option.none => { }
        }
        out.append(stage1_driver_doc_expr_text(a.arg_value))
        i += 1
    }
    return out.to_string()
}

function stage1_driver_doc_param_text(p: Stage1AstParam) -> string {
    if p.pself then {
        if p.pmutable then {
            return "mutable self"
        }
        return "self"
    }
    let mutable out = new_string_builder()
    if p.pmutable then {
        out.append("mutable ")
    }
    out.append(p.pname)
    out.append(": ")
    out.append(stage1_ast_type_text(p.ptype))
    when p.pdefault is {
        Option.some(value: e) => {
            out.append(" = ")
            out.append(stage1_driver_doc_expr_text(e))
        }
        Option.none => { }
    }
    return out.to_string()
}

function stage1_driver_doc_join_exprs(items: [Stage1AstExpr], separator: string) -> string {
    let mutable out = new_string_builder()
    let mutable i = 0
    while i < items.length() {
        if i > 0 then {
            out.append(separator)
        }
        out.append(stage1_driver_doc_expr_text(items[i]))
        i += 1
    }
    return out.to_string()
}

function stage1_driver_doc_expr_text(e: Stage1AstExpr) -> string {
    when e.desc is {
        Stage1AstExprDesc.e_lit(lit: lit) => { return stage1_driver_doc_literal_text(lit) }
        Stage1AstExprDesc.e_unit => { return "()" }
        Stage1AstExprDesc.e_var(name: n) => { return n }
        Stage1AstExprDesc.e_self => { return "self" }
        Stage1AstExprDesc.e_unary(op: op, operand: inner) => {
            if op == "not" then {
                return "not " + stage1_driver_doc_expr_text(inner)
            }
            return op + stage1_driver_doc_expr_text(inner)
        }
        Stage1AstExprDesc.e_binary(op: op, left: left, right: right) => {
            return stage1_driver_doc_expr_text(left) + " " + op + " " + stage1_driver_doc_expr_text(right)
        }
        Stage1AstExprDesc.e_range(start: start_expr, stop: stop_expr, inclusive: inclusive) => {
            if inclusive then {
                return stage1_driver_doc_expr_text(start_expr) + " through " + stage1_driver_doc_expr_text(stop_expr)
            }
            return stage1_driver_doc_expr_text(start_expr) + " until " + stage1_driver_doc_expr_text(stop_expr)
        }
        Stage1AstExprDesc.e_is(value: inner, ty: ty) => {
            return stage1_driver_doc_expr_text(inner) + " is " + stage1_ast_type_text(ty)
        }
        Stage1AstExprDesc.e_as(value: inner, ty: ty) => {
            return stage1_driver_doc_expr_text(inner) + " as " + stage1_ast_type_text(ty)
        }
        Stage1AstExprDesc.e_call(callee: callee, args: args) => {
            return stage1_driver_doc_expr_text(callee) + "(" + stage1_driver_doc_args_text(args) + ")"
        }
        Stage1AstExprDesc.e_method_call(receiver: recv, name: n, args: args) => {
            return stage1_driver_doc_expr_text(recv) + "." + n + "(" + stage1_driver_doc_args_text(args) + ")"
        }
        Stage1AstExprDesc.e_member(receiver: recv, name: n) => {
            return stage1_driver_doc_expr_text(recv) + "." + n
        }
        Stage1AstExprDesc.e_index(target: target, index: idx) => {
            return stage1_driver_doc_expr_text(target) + "[" + stage1_driver_doc_expr_text(idx) + "]"
        }
        Stage1AstExprDesc.e_slice(target: target, start_kind: sk, stop_kind: st) => {
            let mutable start_s = ""
            when sk is {
                Stage1AstSliceStart.slice_start_from(value: inner) => {
                    start_s = "from " + stage1_driver_doc_expr_text(inner)
                }
                Stage1AstSliceStart.slice_start_omitted => { }
            }
            let mutable stop_s = ""
            when st is {
                Stage1AstSliceStop.slice_stop_until(value: inner) => {
                    if start_s == "" then {
                        stop_s = "until " + stage1_driver_doc_expr_text(inner)
                    } else {
                        stop_s = " until " + stage1_driver_doc_expr_text(inner)
                    }
                }
                Stage1AstSliceStop.slice_stop_through(value: inner) => {
                    if start_s == "" then {
                        stop_s = "through " + stage1_driver_doc_expr_text(inner)
                    } else {
                        stop_s = " through " + stage1_driver_doc_expr_text(inner)
                    }
                }
                Stage1AstSliceStop.slice_stop_omitted => { }
            }
            return stage1_driver_doc_expr_text(target) + "[" + start_s + stop_s + "]"
        }
        Stage1AstExprDesc.e_list(items: items) => {
            return "[" + stage1_driver_doc_join_exprs(items, ", ") + "]"
        }
        Stage1AstExprDesc.e_map(entries: entries) => {
            let mutable out = new_string_builder()
            out.append_char('{')
            let mutable i = 0
            while i < entries.length() {
                if i > 0 then {
                    out.append(", ")
                }
                out.append(stage1_driver_doc_expr_text(entries[i].map_key))
                out.append(": ")
                out.append(stage1_driver_doc_expr_text(entries[i].map_value))
                i += 1
            }
            out.append_char('}')
            return out.to_string()
        }
        Stage1AstExprDesc.e_tuple(items: items) => {
            return "(" + stage1_driver_doc_join_exprs(items, ", ") + ")"
        }
        Stage1AstExprDesc.e_anon_func(value: fd) => {
            let mutable out = new_string_builder()
            out.append("function (")
            let mutable i = 0
            while i < fd.fparams.length() {
                if i > 0 then {
                    out.append(", ")
                }
                out.append(stage1_driver_doc_param_text(fd.fparams[i]))
                i += 1
            }
            out.append(")")
            when fd.fret is {
                Option.some(value: t) => {
                    out.append(" -> ")
                    out.append(stage1_ast_type_text(t))
                }
                Option.none => { }
            }
            out.append(" ")
            out.append_char('{')
            out.append(" ... ")
            out.append_char('}')
            return out.to_string()
        }
        Stage1AstExprDesc.e_channel_new(elem: elem, direction: dir) => {
            let mutable out = new_string_builder()
            out.append("Channel<")
            when dir is {
                Option.some(value: d) => {
                    out.append(d)
                    out.append(": ")
                }
                Option.none => { }
            }
            out.append(stage1_ast_type_text(elem))
            out.append(">()")
            return out.to_string()
        }
        Stage1AstExprDesc.e_inline_asm(value: ia) => {
            return "asm(\"" + stage1_driver_doc_escape_string(ia.ia_template) + "\")"
        }
    }
    return "?"
}

function stage1_driver_doc_type_params_text(names: [string]) -> string {
    if names.length() == 0 then {
        return ""
    }
    return "<" + stage1_driver_doc_join_strings(names, ", ") + ">"
}

function stage1_driver_doc_function_text(fd: Stage1AstFuncDecl) -> string {
    let mutable out = new_string_builder()
    if fd.fnaked then {
        out.append("naked ")
    }
    out.append("function ")
    out.append(fd.fname)
    out.append(stage1_driver_doc_type_params_text(fd.ftype_params))
    out.append("(")
    let mutable i = 0
    while i < fd.fparams.length() {
        if i > 0 then {
            out.append(", ")
        }
        out.append(stage1_driver_doc_param_text(fd.fparams[i]))
        i += 1
    }
    out.append(")")
    when fd.fret is {
        Option.some(value: t) => {
            out.append(" -> ")
            out.append(stage1_ast_type_text(t))
        }
        Option.none => { }
    }
    return out.to_string()
}

function stage1_driver_doc_field_text(f: Stage1AstFieldDecl) -> string {
    return f.fld_name + ": " + stage1_ast_type_text(f.fld_type)
}

function stage1_driver_doc_signature_lines(decl: Stage1AstDecl) -> [string] {
    let mutable lines: [string] = []
    when decl is {
        Stage1AstDecl.d_function(value: fd) => {
            lines.push(stage1_driver_doc_function_text(fd))
        }
        Stage1AstDecl.d_record(value: rd) => {
            let header = "record " + rd.rec_name + stage1_driver_doc_type_params_text(rd.rec_type_params)
            if rd.rec_fields.length() == 0 and rd.rec_methods.length() == 0 then {
                lines.push(header + " {{}}")
            } else {
                lines.push(header + " {{")
                let mutable i = 0
                while i < rd.rec_fields.length() {
                    lines.push("    " + stage1_driver_doc_field_text(rd.rec_fields[i]))
                    i += 1
                }
                i = 0
                while i < rd.rec_methods.length() {
                    lines.push("    " + stage1_driver_doc_function_text(rd.rec_methods[i]))
                    i += 1
                }
                lines.push("}}")
            }
        }
        Stage1AstDecl.d_choice(value: cd) => {
            let header = "choice " + cd.choice_name + stage1_driver_doc_type_params_text(cd.choice_type_params)
            if cd.choice_variants.length() == 0 then {
                lines.push(header + " {{}}")
            } else {
                lines.push(header + " {{")
                let mutable i = 0
                while i < cd.choice_variants.length() {
                    let v = cd.choice_variants[i]
                    if v.var_fields.length() == 0 then {
                        lines.push("    " + v.var_name)
                    } else {
                        let mutable line = "    " + v.var_name + "("
                        let mutable j = 0
                        while j < v.var_fields.length() {
                            if j > 0 then {
                                line = line + ", "
                            }
                            line = line + stage1_driver_doc_field_text(v.var_fields[j])
                            j += 1
                        }
                        line = line + ")"
                        lines.push(line)
                    }
                    i += 1
                }
                lines.push("}}")
            }
        }
        Stage1AstDecl.d_interface(value: idf) => {
            let header = "interface " + idf.iface_name + stage1_driver_doc_type_params_text(idf.iface_type_params)
            if idf.iface_methods.length() == 0 then {
                lines.push(header + " {{}}")
            } else {
                lines.push(header + " {{")
                let mutable i = 0
                while i < idf.iface_methods.length() {
                    let entry = idf.iface_methods[i]
                    let (method_decl, _mpos) = entry
                    lines.push("    " + stage1_driver_doc_function_text(method_decl))
                    i += 1
                }
                lines.push("}}")
            }
        }
        Stage1AstDecl.d_newtype(name: n, type_params: tps, ty: ty, pos: _) => {
            lines.push("newtype " + n + stage1_driver_doc_type_params_text(tps) + " = " + stage1_ast_type_text(ty))
        }
        Stage1AstDecl.d_alias(name: n, type_params: tps, ty: ty, pos: _) => {
            lines.push("alias " + n + stage1_driver_doc_type_params_text(tps) + " = " + stage1_ast_type_text(ty))
        }
        Stage1AstDecl.d_constant(name: n, ty: ty_opt, value: value, pos: _) => {
            let mutable line = "constant " + n
            when ty_opt is {
                Option.some(value: t) => {
                    line = line + ": " + stage1_ast_type_text(t)
                }
                Option.none => { }
            }
            line = line + " = " + stage1_driver_doc_expr_text(value)
            lines.push(line)
        }
        _ => { }
    }
    return lines
}

function stage1_driver_doc_kind_name(decl: Stage1AstDecl) -> string {
    when decl is {
        Stage1AstDecl.d_function(value: _) => { return "function" }
        Stage1AstDecl.d_record(value: _) => { return "record" }
        Stage1AstDecl.d_choice(value: _) => { return "choice" }
        Stage1AstDecl.d_interface(value: _) => { return "interface" }
        Stage1AstDecl.d_newtype(name: _, type_params: _, ty: _, pos: _) => { return "newtype" }
        Stage1AstDecl.d_alias(name: _, type_params: _, ty: _, pos: _) => { return "alias" }
        Stage1AstDecl.d_constant(name: _, ty: _, value: _, pos: _) => { return "constant" }
        _ => { return "declaration" }
    }
    return "declaration"
}

function stage1_driver_doc_decl_name(decl: Stage1AstDecl) -> string {
    when decl is {
        Stage1AstDecl.d_function(value: fd) => { return fd.fname }
        Stage1AstDecl.d_record(value: rd) => { return rd.rec_name }
        Stage1AstDecl.d_choice(value: cd) => { return cd.choice_name }
        Stage1AstDecl.d_interface(value: idf) => { return idf.iface_name }
        Stage1AstDecl.d_newtype(name: n, type_params: _, ty: _, pos: _) => { return n }
        Stage1AstDecl.d_alias(name: n, type_params: _, ty: _, pos: _) => { return n }
        Stage1AstDecl.d_constant(name: n, ty: _, value: _, pos: _) => { return n }
        _ => { return "" }
    }
    return ""
}

function stage1_driver_doc_decl_pos(decl: Stage1AstDecl) -> Stage1AstPos {
    when decl is {
        Stage1AstDecl.d_function(value: fd) => { return fd.fpos }
        Stage1AstDecl.d_record(value: rd) => { return rd.rec_pos }
        Stage1AstDecl.d_choice(value: cd) => { return cd.choice_pos }
        Stage1AstDecl.d_interface(value: idf) => { return idf.iface_pos }
        Stage1AstDecl.d_newtype(name: _, type_params: _, ty: _, pos: p) => { return p }
        Stage1AstDecl.d_alias(name: _, type_params: _, ty: _, pos: p) => { return p }
        Stage1AstDecl.d_constant(name: _, ty: _, value: _, pos: p) => { return p }
        Stage1AstDecl.d_module(name: _, pos: p) => { return p }
        Stage1AstDecl.d_import(path: _, alias_name: _, pos: p) => { return p }
        Stage1AstDecl.d_global_asm(template: _, pos: p) => { return p }
    }
    return Stage1AstPos(line: 1, column: 1)
}

function stage1_driver_doc_list_contains(items: [string], value: string) -> boolean {
    let mutable i = 0
    while i < items.length() {
        if items[i] == value then {
            return true
        }
        i += 1
    }
    return false
}

function stage1_driver_doc_is_doc_decl(decl: Stage1AstDecl) -> boolean {
    when decl is {
        Stage1AstDecl.d_function(value: _) => { return true }
        Stage1AstDecl.d_record(value: _) => { return true }
        Stage1AstDecl.d_choice(value: _) => { return true }
        Stage1AstDecl.d_interface(value: _) => { return true }
        Stage1AstDecl.d_newtype(name: _, type_params: _, ty: _, pos: _) => { return true }
        Stage1AstDecl.d_alias(name: _, type_params: _, ty: _, pos: _) => { return true }
        Stage1AstDecl.d_constant(name: _, ty: _, value: _, pos: _) => { return true }
        _ => { return false }
    }
    return false
}

function stage1_driver_doc_is_exported(program: Stage1AstProgram, decl: Stage1AstDecl) -> boolean {
    when decl is {
        Stage1AstDecl.d_function(value: fd) => { return fd.fexport }
        Stage1AstDecl.d_record(value: rd) => { return rd.rec_export }
        Stage1AstDecl.d_choice(value: cd) => { return cd.choice_export }
        Stage1AstDecl.d_interface(value: idf) => { return idf.iface_export }
        Stage1AstDecl.d_newtype(name: n, type_params: _, ty: _, pos: _) => {
            return stage1_driver_doc_list_contains(program.decl_exports, n)
        }
        Stage1AstDecl.d_alias(name: n, type_params: _, ty: _, pos: _) => {
            return stage1_driver_doc_list_contains(program.decl_exports, n)
        }
        Stage1AstDecl.d_constant(name: n, ty: _, value: _, pos: _) => {
            return stage1_driver_doc_list_contains(program.decl_exports, n)
        }
        _ => { return false }
    }
    return false
}

function stage1_driver_doc_is_documented(program: Stage1AstProgram, decl: Stage1AstDecl, is_all: boolean) -> boolean {
    if not stage1_driver_doc_is_doc_decl(decl) then {
        return false
    }
    if is_all then {
        return true
    }
    if program.decl_exports.length() == 0 then {
        return true
    }
    return stage1_driver_doc_is_exported(program, decl)
}

function stage1_driver_doc_module_name_of(file: string, program: Stage1AstProgram) -> string {
    when program.module_name is {
        Option.some(value: name) => { return name }
        Option.none => { }
    }
    let base = stage1_driver_posix_basename(file)
    if strings.ends_with(base, ".x") then {
        return base[from 0 until base.length() - 2]
    }
    return base
}

function stage1_driver_doc_doc_line_of(raw: string) -> Option<string> {
    let s = stage1_driver_doc_trim(raw)
    if strings.starts_with(s, "///") then {
        let rest = s[from 3 until s.length()]
        if rest.length() > 0 and rest[0] == ' ' then {
            return Option.some(value: rest[from 1 until rest.length()])
        }
        return Option.some(value: rest)
    }
    if strings.starts_with(s, "//") then {
        let rest = s[from 2 until s.length()]
        if rest.length() > 0 and rest[0] == ' ' then {
            return Option.some(value: rest[from 1 until rest.length()])
        }
        return Option.some(value: rest)
    }
    return Option.none
}

function stage1_driver_doc_extract_doc(lines: [string], decl_line: integer) -> Option<string> {
    let n = lines.length()
    let mutable i = decl_line - 2
    let mutable collected: [string] = []
    let mutable running = true
    while running and i >= 0 and i < n {
        when stage1_driver_doc_doc_line_of(lines[i]) is {
            Option.some(value: text) => { collected.push(text) }
            Option.none => { running = false }
        }
        i -= 1
    }
    let mutable ordered: [string] = []
    let mutable k = collected.length() - 1
    while k >= 0 {
        ordered.push(collected[k])
        k -= 1
    }
    let mutable start = 0
    let mutable stop = ordered.length()
    while start < stop and ordered[start] == "" {
        start += 1
    }
    while stop > start and ordered[stop - 1] == "" {
        stop -= 1
    }
    if start >= stop then {
        return Option.none
    }
    let mutable kept: [string] = []
    let mutable j = start
    while j < stop {
        kept.push(ordered[j])
        j += 1
    }
    return Option.some(value: stage1_driver_doc_join_strings(kept, "\n"))
}

function stage1_driver_doc_render(file: string, source: string, program: Stage1AstProgram, is_all: boolean) -> string {
    let lines = stage1_driver_split_lines(source)
    let mutable decls: [Stage1AstDecl] = []
    let mutable i = 0
    while i < program.declarations.length() {
        let decl = program.declarations[i]
        if stage1_driver_doc_is_documented(program, decl, is_all) then {
            decls.push(decl)
        }
        i += 1
    }
    let mutable fn = 0
    let mutable rec_c = 0
    let mutable ch = 0
    let mutable iface = 0
    let mutable nt = 0
    let mutable al = 0
    let mutable co = 0
    let mutable total = 0
    i = 0
    while i < decls.length() {
        when decls[i] is {
            Stage1AstDecl.d_function(value: _) => { fn += 1; total += 1 }
            Stage1AstDecl.d_record(value: _) => { rec_c += 1; total += 1 }
            Stage1AstDecl.d_choice(value: _) => { ch += 1; total += 1 }
            Stage1AstDecl.d_interface(value: _) => { iface += 1; total += 1 }
            Stage1AstDecl.d_newtype(name: _, type_params: _, ty: _, pos: _) => { nt += 1; total += 1 }
            Stage1AstDecl.d_alias(name: _, type_params: _, ty: _, pos: _) => { al += 1; total += 1 }
            Stage1AstDecl.d_constant(name: _, ty: _, value: _, pos: _) => { co += 1; total += 1 }
            _ => { }
        }
        i += 1
    }
    let summary = "Summary: " + string(total) + " declarations (functions: " + string(fn) + ", records: " + string(rec_c) + ", choices: " + string(ch) + ", interfaces: " + string(iface) + ", newtypes: " + string(nt) + ", aliases: " + string(al) + ", constants: " + string(co) + ")"
    let mutable sections: [string] = []
    i = 0
    while i < decls.length() {
        let decl = decls[i]
        let heading = "## " + stage1_driver_doc_kind_name(decl) + " " + stage1_driver_doc_decl_name(decl)
        let sig_lines = stage1_driver_doc_signature_lines(decl)
        let mutable sig_block = heading + "\n\n```x\n" + stage1_driver_doc_join_strings(sig_lines, "\n") + "\n```"
        let pos = stage1_driver_doc_decl_pos(decl)
        when stage1_driver_doc_extract_doc(lines, pos.line) is {
            Option.some(value: doc_text) => {
                sig_block = sig_block + "\n\n" + doc_text
            }
            Option.none => { }
        }
        sections.push(sig_block)
        i += 1
    }
    let mutable parts: [string] = []
    parts.push("# module " + stage1_driver_doc_module_name_of(file, program))
    parts.push(summary)
    i = 0
    while i < sections.length() {
        parts.push(sections[i])
        i += 1
    }
    return stage1_driver_doc_join_strings(parts, "\n\n") + "\n"
}

function stage1_driver_doc_source(file: string, source: string, is_all: boolean) -> Stage1DriverDocResult {
    when stage1_parser_parse(source) is {
        Result.ok(value: program) => {
            return Stage1DriverDocResult.doc_ok(markdown: stage1_driver_doc_render(file, source, program, is_all))
        }
        Result.error(problem: e) => {
            let err = stage1_driver_error_phase(e.message, e.line, e.column, "parse")
            return Stage1DriverDocResult.doc_parse_failed(error_text: stage1_driver_format_error(file, source, err))
        }
    }
    return Stage1DriverDocResult.doc_parse_failed(error_text: "")
}

// ---------------------------------------------------------------- xfmt formatter
// Port of compiler/lib/xfmt.ml: a token-stream formatter working from the
// stage1 lexer's comment-capturing scan.  Comments are interleaved by source
// offset; an annotation pass mirroring the parser grammar classifies braces,
// generic angle brackets, type contexts and record/choice/interface member
// boundaries before printing.

record Stage1FmtError {
    message: string,
    line: integer,
    column: integer,
}

record Stage1DriverFmtArgs {
    write: boolean,
    list_changed: boolean,
    diff: boolean,
    ast_check: boolean,
    help: boolean,
    files: [string],
    error: string,
}

function stage1_driver_parse_fmt_args(args: [string]) -> Stage1DriverFmtArgs {
    let mutable write = false
    let mutable list_changed = false
    let mutable diff = false
    let mutable ast_check = false
    let mutable help = false
    let mutable files: [string] = []
    let mutable error = ""
    let mutable stopped = false
    let mutable i = 0
    while i < args.length() and error == "" and not help and not stopped {
        let a = args[i]
        if a == "--" then {
            let mutable out: [string] = []
            let mutable k = files.length() - 1
            while k >= 0 {
                out.push(files[k])
                k -= 1
            }
            let mutable j = i + 1
            while j < args.length() {
                out.push(args[j])
                j += 1
            }
            files = out
            stopped = true
        } else if a == "-" then {
            files.push(a)
            i += 1
        } else if stage1_driver_cli_is_option(a) then {
            if a == "-h" or a == "--help" then {
                help = true
            } else if a == "-w" or a == "--write" then {
                write = true
                i += 1
            } else if a == "-l" or a == "--list" then {
                list_changed = true
                i += 1
            } else if a == "--check" then {
                list_changed = true
                i += 1
            } else if a == "-d" or a == "--diff" then {
                diff = true
                i += 1
            } else if a == "--ast-check" then {
                ast_check = true
                i += 1
            } else {
                error = "unknown option `" + a + "`"
            }
        } else {
            files.push(a)
            i += 1
        }
    }
    return Stage1DriverFmtArgs(
        write: write, list_changed: list_changed, diff: diff,
        ast_check: ast_check, help: help, files: files, error: error)
}

// ---- annotation pass state ----------------------------------------------

choice Stage1FmtBraceKind {
    fb_block,
    fb_record,
    fb_choice,
    fb_interface,
    fb_map,
}

record Stage1FmtAnnot {
    brace_kind: Option<Stage1FmtBraceKind>,
    generic: boolean,
    type_ctx: boolean,
    member_end: boolean,
    member_sep: boolean,
}

record Stage1FmtATok {
    tok: Stage1Token,
    kind: Stage1TokenKind,
}

record Stage1FmtAnnotState {
    atoks: [Stage1FmtATok],
    an: integer,
    ai: integer,
    stop_is: boolean,
    ann: [Stage1FmtAnnot],
}

function stage1_fmt_kind_op_or(kind: Stage1TokenKind, fallback: string) -> string {
    when kind is {
        Stage1TokenKind.operator(text: t) => { return t }
        _ => { }
    }
    return fallback
}

function stage1_fmt_kind_kw_or(kind: Stage1TokenKind, fallback: string) -> string {
    when kind is {
        Stage1TokenKind.keyword(name: k) => { return k }
        _ => { }
    }
    return fallback
}

function stage1_fmt_kind_ident_or(kind: Stage1TokenKind, fallback: string) -> string {
    when kind is {
        Stage1TokenKind.identifier(name: n) => { return n }
        _ => { }
    }
    return fallback
}

function stage1_fmt_kind_is_ident(kind: Stage1TokenKind) -> boolean {
    when kind is {
        Stage1TokenKind.identifier(name: _) => { return true }
        _ => { }
    }
    return false
}

function stage1_fmt_kind_is_underscore(kind: Stage1TokenKind) -> boolean {
    when kind is {
        Stage1TokenKind.underscore => { return true }
        _ => { }
    }
    return false
}

function stage1_fmt_kind_is_literal(kind: Stage1TokenKind) -> boolean {
    when kind is {
        Stage1TokenKind.integer_literal(value: _) => { return true }
        Stage1TokenKind.float_literal(value: _) => { return true }
        Stage1TokenKind.character_literal(value: _) => { return true }
        Stage1TokenKind.string_literal(fragments: _) => { return true }
        Stage1TokenKind.raw_string_literal(value: _) => { return true }
        _ => { }
    }
    return false
}

function stage1_fmt_kind_is_value(kind: Stage1TokenKind) -> boolean {
    when kind is {
        Stage1TokenKind.identifier(name: _) => { return true }
        Stage1TokenKind.integer_literal(value: _) => { return true }
        Stage1TokenKind.float_literal(value: _) => { return true }
        Stage1TokenKind.character_literal(value: _) => { return true }
        Stage1TokenKind.string_literal(fragments: _) => { return true }
        Stage1TokenKind.raw_string_literal(value: _) => { return true }
        Stage1TokenKind.underscore => { return true }
        _ => { }
    }
    return false
}

function stage1_fmt_kind_is_eof(kind: Stage1TokenKind) -> boolean {
    when kind is {
        Stage1TokenKind.eof => { return true }
        _ => { }
    }
    return false
}

function stage1_fmt_kind_is_sep(kind: Stage1TokenKind) -> boolean {
    when kind is {
        Stage1TokenKind.statement_separator => { return true }
        _ => { }
    }
    return false
}

function stage1_fmt_kind_is_kw(kind: Stage1TokenKind, word: string) -> boolean {
    when kind is {
        Stage1TokenKind.keyword(name: k) => { return k == word }
        _ => { }
    }
    return false
}

function stage1_fmt_kind_is_op(kind: Stage1TokenKind, text: string) -> boolean {
    when kind is {
        Stage1TokenKind.operator(text: t) => { return t == text }
        _ => { }
    }
    return false
}

function stage1_fmt_a_peek(p: Stage1FmtAnnotState) -> Stage1FmtATok {
    if p.an <= 0 then {
        return Stage1FmtATok(tok: Stage1Token(kind: Stage1TokenKind.eof, line: 1, column: 1, offset: 0), kind: Stage1TokenKind.eof)
    }
    let idx = p.ai
    if idx >= p.an then {
        return p.atoks[p.an - 1]
    }
    return p.atoks[idx]
}

function stage1_fmt_a_peek_n(p: Stage1FmtAnnotState, n: integer) -> Stage1FmtATok {
    if p.an <= 0 then {
        return Stage1FmtATok(tok: Stage1Token(kind: Stage1TokenKind.eof, line: 1, column: 1, offset: 0), kind: Stage1TokenKind.eof)
    }
    let j = p.ai + n
    if j < p.an then {
        return p.atoks[j]
    }
    return p.atoks[p.an - 1]
}

function stage1_fmt_a_is_op(p: Stage1FmtAnnotState, text: string) -> boolean {
    return stage1_fmt_kind_is_op(stage1_fmt_a_peek(p).kind, text)
}

function stage1_fmt_a_is_kw(p: Stage1FmtAnnotState, word: string) -> boolean {
    return stage1_fmt_kind_is_kw(stage1_fmt_a_peek(p).kind, word)
}

function stage1_fmt_a_is_ident(p: Stage1FmtAnnotState) -> boolean {
    return stage1_fmt_kind_is_ident(stage1_fmt_a_peek(p).kind)
}

function stage1_fmt_a_is_underscore(p: Stage1FmtAnnotState) -> boolean {
    return stage1_fmt_kind_is_underscore(stage1_fmt_a_peek(p).kind)
}

function stage1_fmt_a_fail(p: Stage1FmtAnnotState, message: string) {
    let tok = stage1_fmt_a_peek(p).tok
    throw Stage1FmtError(
        message: "xfmt annotation pass: " + message,
        line: tok.line, column: tok.column)
}

function stage1_fmt_a_adv(mutable p: Stage1FmtAnnotState) -> Stage1FmtATok {
    let idx = p.ai
    let t = stage1_fmt_a_peek(p)
    if p.ai < p.an - 1 then {
        p.ai += 1
    }
    return t
}

function stage1_fmt_a_adv_t(mutable p: Stage1FmtAnnotState) -> Stage1FmtATok {
    if p.ai >= 0 and p.ai < p.ann.length() then {
        p.ann[p.ai].type_ctx = true
    }
    return stage1_fmt_a_adv(p)
}

function stage1_fmt_a_accept_op(mutable p: Stage1FmtAnnotState, text: string) -> boolean {
    if stage1_fmt_a_is_op(p, text) then {
        stage1_fmt_a_adv(p)
        return true
    }
    return false
}

function stage1_fmt_a_accept_op_t(mutable p: Stage1FmtAnnotState, text: string) -> boolean {
    if stage1_fmt_a_is_op(p, text) then {
        stage1_fmt_a_adv_t(p)
        return true
    }
    return false
}

function stage1_fmt_a_accept_kw(mutable p: Stage1FmtAnnotState, word: string) -> boolean {
    if stage1_fmt_a_is_kw(p, word) then {
        stage1_fmt_a_adv(p)
        return true
    }
    return false
}

function stage1_fmt_a_accept_kw_t(mutable p: Stage1FmtAnnotState, word: string) -> boolean {
    if stage1_fmt_a_is_kw(p, word) then {
        stage1_fmt_a_adv_t(p)
        return true
    }
    return false
}

function stage1_fmt_a_expect_op(mutable p: Stage1FmtAnnotState, text: string) {
    if stage1_fmt_a_is_op(p, text) then {
        stage1_fmt_a_adv(p)
    } else {
        stage1_fmt_a_fail(p, "expected `" + text + "`")
    }
}

function stage1_fmt_a_expect_op_t(mutable p: Stage1FmtAnnotState, text: string) {
    if stage1_fmt_a_is_op(p, text) then {
        stage1_fmt_a_adv_t(p)
    } else {
        stage1_fmt_a_fail(p, "expected `" + text + "` in a type")
    }
}

function stage1_fmt_a_expect_kw(mutable p: Stage1FmtAnnotState, word: string) {
    if stage1_fmt_a_is_kw(p, word) then {
        stage1_fmt_a_adv(p)
    } else {
        stage1_fmt_a_fail(p, "expected keyword `" + word + "`")
    }
}

function stage1_fmt_a_expect_kw_t(mutable p: Stage1FmtAnnotState, word: string) {
    if stage1_fmt_a_is_kw(p, word) then {
        stage1_fmt_a_adv_t(p)
    } else {
        stage1_fmt_a_fail(p, "expected keyword `" + word + "` in a type")
    }
}

function stage1_fmt_a_expect_ident(mutable p: Stage1FmtAnnotState) -> string {
    let t = stage1_fmt_a_peek(p)
    when t.kind is {
        Stage1TokenKind.identifier(name: n) => {
            stage1_fmt_a_adv(p)
            return n
        }
        _ => { }
    }
    stage1_fmt_a_fail(p, "expected an identifier")
    return ""
}

function stage1_fmt_a_expect_ident_t(mutable p: Stage1FmtAnnotState) -> string {
    let t = stage1_fmt_a_peek(p)
    when t.kind is {
        Stage1TokenKind.identifier(name: n) => {
            stage1_fmt_a_adv_t(p)
            return n
        }
        _ => { }
    }
    stage1_fmt_a_fail(p, "expected an identifier in a type")
    return ""
}

function stage1_fmt_a_expect_member_name(mutable p: Stage1FmtAnnotState) -> string {
    let t = stage1_fmt_a_peek(p)
    when t.kind is {
        Stage1TokenKind.identifier(name: n) => {
            stage1_fmt_a_adv(p)
            return n
        }
        Stage1TokenKind.keyword(name: n) => {
            stage1_fmt_a_adv(p)
            return n
        }
        _ => { }
    }
    stage1_fmt_a_fail(p, "expected a member name")
    return ""
}

function stage1_fmt_a_expect_member_name_t(mutable p: Stage1FmtAnnotState) -> string {
    let t = stage1_fmt_a_peek(p)
    when t.kind is {
        Stage1TokenKind.identifier(name: n) => {
            stage1_fmt_a_adv_t(p)
            return n
        }
        Stage1TokenKind.keyword(name: n) => {
            stage1_fmt_a_adv_t(p)
            return n
        }
        _ => { }
    }
    stage1_fmt_a_fail(p, "expected a member name in a type")
    return ""
}

function stage1_fmt_a_skip_seps(mutable p: Stage1FmtAnnotState) -> integer {
    let mutable count = 0
    while stage1_fmt_kind_is_sep(stage1_fmt_a_peek(p).kind) {
        stage1_fmt_a_adv(p)
        count += 1
    }
    return count
}

function stage1_fmt_a_require_sep(mutable p: Stage1FmtAnnotState, what: string) {
    if stage1_fmt_kind_is_sep(stage1_fmt_a_peek(p).kind) then {
        stage1_fmt_a_skip_seps(p)
    } else if stage1_fmt_kind_is_eof(stage1_fmt_a_peek(p).kind) then {
    } else if stage1_fmt_a_is_op(p, "}}") then {
    } else {
        stage1_fmt_a_fail(p, "expected a separator after " + what)
    }
}

function stage1_fmt_a_skip_seps_and_commas(mutable p: Stage1FmtAnnotState, mark_member: boolean) {
    let mutable keep = true
    while keep {
        let t = stage1_fmt_a_peek(p)
        when t.kind is {
            Stage1TokenKind.statement_separator => {
                stage1_fmt_a_adv(p)
            }
            Stage1TokenKind.operator(text: op) => {
                if op == "," then {
                    if mark_member then {
                        p.ann[p.ai].member_sep = true
                    }
                    stage1_fmt_a_adv(p)
                } else {
                    keep = false
                }
            }
            _ => {
                keep = false
            }
        }
    }
}

function stage1_fmt_a_mark_member_end(mutable p: Stage1FmtAnnotState) {
    if p.ai > 0 then {
        p.ann[p.ai - 1].member_end = true
    }
}

function stage1_fmt_a_expect_generic_lt(mutable p: Stage1FmtAnnotState) {
    if stage1_fmt_a_is_op(p, "<") then {
        let idx = p.ai
        p.ann[idx].generic = true
        p.ann[idx].type_ctx = true
        stage1_fmt_a_adv(p)
    } else {
        stage1_fmt_a_fail(p, "expected `<` for type arguments")
    }
}

function stage1_fmt_a_expect_gt(mutable p: Stage1FmtAnnotState) {
    let t = stage1_fmt_a_peek(p)
    when t.kind is {
        Stage1TokenKind.operator(text: op) => {
            if op == ">" then {
                let idx = p.ai
                p.ann[idx].generic = true
                p.ann[idx].type_ctx = true
                stage1_fmt_a_adv(p)
            } else if op == ">>" then {
                let idx = p.ai
                p.ann[idx].generic = true
                p.ann[idx].type_ctx = true
                p.atoks[idx] = Stage1FmtATok(
                    tok: t.tok,
                    kind: Stage1TokenKind.operator(text: ">"))
            } else {
                stage1_fmt_a_fail(p, "expected `>` to close type arguments")
            }
        }
        _ => {
            stage1_fmt_a_fail(p, "expected `>` to close type arguments")
        }
    }
}

function stage1_fmt_a_expect_block_open(mutable p: Stage1FmtAnnotState, kind: Stage1FmtBraceKind) {
    if stage1_fmt_a_is_op(p, "{{") then {
        let idx = p.ai
        p.ann[idx].brace_kind = Option.some(value: kind)
        stage1_fmt_a_adv(p)
    } else {
        stage1_fmt_a_fail(p, "expected `{{`")
    }
}

function stage1_fmt_a_parse_type(mutable p: Stage1FmtAnnotState) {
    stage1_fmt_a_parse_union_type(p)
}

function stage1_fmt_a_parse_union_type(mutable p: Stage1FmtAnnotState) {
    stage1_fmt_a_parse_primary_type(p)
    while stage1_fmt_a_accept_op_t(p, "|") {
        stage1_fmt_a_parse_primary_type(p)
    }
}

function stage1_fmt_a_parse_primary_type(mutable p: Stage1FmtAnnotState) {
    let t = stage1_fmt_a_peek(p)
    let op = stage1_fmt_kind_op_or(t.kind, "")
    let kw = stage1_fmt_kind_kw_or(t.kind, "")
    let ident = stage1_fmt_kind_ident_or(t.kind, "")
    if kw == "function" then {
        stage1_fmt_a_adv_t(p)
        stage1_fmt_a_expect_op_t(p, "(")
        stage1_fmt_a_parse_type_list(p, ")")
        stage1_fmt_a_expect_op_t(p, ")")
        if stage1_fmt_a_accept_op_t(p, "->") then {
            stage1_fmt_a_parse_type(p)
        }
    } else if kw == "any" then {
        stage1_fmt_a_adv_t(p)
    } else if op == "(" then {
        stage1_fmt_a_adv_t(p)
        if stage1_fmt_a_accept_op_t(p, ")") then {
        } else {
            stage1_fmt_a_parse_type(p)
            if stage1_fmt_a_accept_op_t(p, ",") then {
                let mutable fmt_loop = true
                while fmt_loop {
                    if stage1_fmt_a_is_op(p, ")") then {
                        fmt_loop = false
                    } else {
                        stage1_fmt_a_parse_type(p)
                        if not (stage1_fmt_a_accept_op_t(p, ",")) then {
                            fmt_loop = false
                        }
                    }
                }
                stage1_fmt_a_expect_op_t(p, ")")
            } else {
                stage1_fmt_a_expect_op_t(p, ")")
            }
        }
    } else if op == "[" then {
        stage1_fmt_a_adv_t(p)
        stage1_fmt_a_parse_type(p)
        if stage1_fmt_a_accept_op_t(p, ";") then {
            when stage1_fmt_a_peek(p).kind is {
                Stage1TokenKind.integer_literal(value: _) => {
                    stage1_fmt_a_adv_t(p)
                }
                _ => {
                    stage1_fmt_a_fail(p, "expected an array length")
                }
            }
            stage1_fmt_a_expect_op_t(p, "]")
        } else {
            stage1_fmt_a_expect_op_t(p, "]")
        }
    } else if op == "{{" then {
        let idx = p.ai
        p.ann[idx].brace_kind = Option.some(value: Stage1FmtBraceKind.fb_map)
        stage1_fmt_a_adv_t(p)
        stage1_fmt_a_parse_type(p)
        stage1_fmt_a_expect_op_t(p, ":")
        stage1_fmt_a_parse_type(p)
        stage1_fmt_a_expect_op_t(p, "}}")
    } else if ident == "Channel" and stage1_fmt_kind_is_op(stage1_fmt_a_peek_n(p, 1).kind, "<") then {
        stage1_fmt_a_adv_t(p)
        stage1_fmt_a_expect_generic_lt(p)
        let n1 = stage1_fmt_a_peek(p)
        let n2 = stage1_fmt_a_peek_n(p, 1)
        let dir = stage1_fmt_kind_ident_or(n1.kind, "")
        if (dir == "send" or dir == "receive") and stage1_fmt_kind_is_op(n2.kind, ":") then {
            stage1_fmt_a_adv_t(p)
            stage1_fmt_a_adv_t(p)
        }
        stage1_fmt_a_parse_type(p)
        stage1_fmt_a_expect_gt(p)
    } else if ident != "" then {
        stage1_fmt_a_adv_t(p)
        while stage1_fmt_a_is_op(p, ".") {
            stage1_fmt_a_adv_t(p)
            stage1_fmt_a_expect_member_name_t(p)
        }
        if stage1_fmt_a_is_op(p, "<") then {
            stage1_fmt_a_expect_generic_lt(p)
            stage1_fmt_a_parse_type_list(p, ">")
            stage1_fmt_a_expect_gt(p)
        }
    } else {
        stage1_fmt_a_fail(p, "expected a type")
    }
}

function stage1_fmt_a_parse_type_list(mutable p: Stage1FmtAnnotState, closer: string) {
    if stage1_fmt_a_is_op(p, closer) then {
    } else {
        let mutable fmt_loop = true
        while fmt_loop {
            stage1_fmt_a_parse_type(p)
            if stage1_fmt_a_accept_op_t(p, ",") then {
                if stage1_fmt_a_is_op(p, closer) then {
                    fmt_loop = false
                }
            } else {
                fmt_loop = false
            }
        }
    }
}

function stage1_fmt_a_parse_type_params(mutable p: Stage1FmtAnnotState) {
    if stage1_fmt_a_is_op(p, "<") then {
        stage1_fmt_a_expect_generic_lt(p)
        let mutable fmt_loop = true
        while fmt_loop and not (stage1_fmt_a_is_op(p, ">")) and not (stage1_fmt_a_is_op(p, ">>")) {
            stage1_fmt_a_expect_ident(p)
            if not (stage1_fmt_a_accept_op(p, ",")) then {
                fmt_loop = false
            }
        }
        stage1_fmt_a_expect_gt(p)
    }
}

function stage1_fmt_a_parse_where_clause(mutable p: Stage1FmtAnnotState) {
    if stage1_fmt_a_accept_kw(p, "where") then {
        let mutable fmt_loop = true
        while fmt_loop {
            stage1_fmt_a_expect_ident(p)
            stage1_fmt_a_expect_op(p, ":")
            stage1_fmt_a_parse_type(p)
            if stage1_fmt_a_accept_op(p, ",") then {
                if stage1_fmt_a_is_kw(p, "{{") or stage1_fmt_a_is_kw(p, "where") then {
                    fmt_loop = false
                }
            } else {
                fmt_loop = false
            }
        }
    }
}

function stage1_fmt_a_parse_expr(mutable p: Stage1FmtAnnotState) {
    stage1_fmt_a_parse_or(p)
}

function stage1_fmt_a_parse_or(mutable p: Stage1FmtAnnotState) {
    stage1_fmt_a_parse_and(p)
    while stage1_fmt_a_accept_kw(p, "or") {
        stage1_fmt_a_parse_and(p)
    }
}

function stage1_fmt_a_parse_and(mutable p: Stage1FmtAnnotState) {
    stage1_fmt_a_parse_not(p)
    while stage1_fmt_a_accept_kw(p, "and") {
        stage1_fmt_a_parse_not(p)
    }
}

function stage1_fmt_a_parse_not(mutable p: Stage1FmtAnnotState) {
    if stage1_fmt_a_is_kw(p, "not") then {
        stage1_fmt_a_adv(p)
        stage1_fmt_a_parse_not(p)
    } else {
        stage1_fmt_a_parse_comparison(p)
    }
}

function stage1_fmt_a_parse_comparison(mutable p: Stage1FmtAnnotState) {
    stage1_fmt_a_parse_range(p)
    let t = stage1_fmt_a_peek(p)
    when t.kind is {
        Stage1TokenKind.keyword(name: k) => {
            if k == "is" and not p.stop_is then {
                stage1_fmt_a_adv(p)
                stage1_fmt_a_parse_type(p)
            } else if k == "in" then {
                stage1_fmt_a_adv(p)
                stage1_fmt_a_parse_range(p)
            }
        }
        Stage1TokenKind.operator(text: op) => {
            if op == "==" or op == "!=" or op == "<" or op == "<=" or op == ">" or op == ">=" then {
                stage1_fmt_a_adv(p)
                stage1_fmt_a_parse_range(p)
            }
        }
        _ => { }
    }
}

function stage1_fmt_a_parse_range(mutable p: Stage1FmtAnnotState) {
    stage1_fmt_a_parse_bitor(p)
    if stage1_fmt_a_is_kw(p, "until") or stage1_fmt_a_is_kw(p, "through") then {
        stage1_fmt_a_adv(p)
        stage1_fmt_a_parse_bitor(p)
    }
}

function stage1_fmt_a_parse_bitor(mutable p: Stage1FmtAnnotState) {
    stage1_fmt_a_parse_bitxor(p)
    while stage1_fmt_a_is_op(p, "|") {
        stage1_fmt_a_adv(p)
        stage1_fmt_a_parse_bitxor(p)
    }
}

function stage1_fmt_a_parse_bitxor(mutable p: Stage1FmtAnnotState) {
    stage1_fmt_a_parse_bitand(p)
    while stage1_fmt_a_is_op(p, "^") {
        stage1_fmt_a_adv(p)
        stage1_fmt_a_parse_bitand(p)
    }
}

function stage1_fmt_a_parse_bitand(mutable p: Stage1FmtAnnotState) {
    stage1_fmt_a_parse_shift(p)
    while stage1_fmt_a_is_op(p, "&") {
        stage1_fmt_a_adv(p)
        stage1_fmt_a_parse_shift(p)
    }
}

function stage1_fmt_a_parse_shift(mutable p: Stage1FmtAnnotState) {
    let mutable fmt_loop = true
    stage1_fmt_a_parse_add(p)
    while fmt_loop {
        if stage1_fmt_a_is_op(p, "<<") or stage1_fmt_a_is_op(p, ">>") then {
            stage1_fmt_a_adv(p)
            stage1_fmt_a_parse_add(p)
        } else {
            fmt_loop = false
        }
    }
}

function stage1_fmt_a_parse_add(mutable p: Stage1FmtAnnotState) {
    let mutable fmt_loop = true
    stage1_fmt_a_parse_mul(p)
    while fmt_loop {
        if stage1_fmt_a_is_op(p, "+") or stage1_fmt_a_is_op(p, "-") then {
            stage1_fmt_a_adv(p)
            stage1_fmt_a_parse_mul(p)
        } else {
            fmt_loop = false
        }
    }
}

function stage1_fmt_a_parse_mul(mutable p: Stage1FmtAnnotState) {
    let mutable fmt_loop = true
    stage1_fmt_a_parse_unary(p)
    while fmt_loop {
        if stage1_fmt_a_is_op(p, "*") or stage1_fmt_a_is_op(p, "/") or stage1_fmt_a_is_op(p, "%") then {
            stage1_fmt_a_adv(p)
            stage1_fmt_a_parse_unary(p)
        } else {
            fmt_loop = false
        }
    }
}

function stage1_fmt_a_parse_unary(mutable p: Stage1FmtAnnotState) {
    if stage1_fmt_a_is_op(p, "-") or stage1_fmt_a_is_op(p, "+") or stage1_fmt_a_is_op(p, "~") then {
        stage1_fmt_a_adv(p)
        stage1_fmt_a_parse_unary(p)
    } else {
        stage1_fmt_a_parse_as(p)
    }
}

function stage1_fmt_a_parse_as(mutable p: Stage1FmtAnnotState) {
    stage1_fmt_a_parse_postfix(p)
    while stage1_fmt_a_accept_kw(p, "as") {
        stage1_fmt_a_parse_type(p)
    }
}

function stage1_fmt_a_parse_postfix(mutable p: Stage1FmtAnnotState) {
    stage1_fmt_a_parse_primary(p)
    let mutable fmt_loop = true
    while fmt_loop {
        if stage1_fmt_a_is_op(p, ".") then {
            stage1_fmt_a_adv(p)
            stage1_fmt_a_expect_member_name(p)
            if stage1_fmt_a_is_op(p, "(") then {
                stage1_fmt_a_parse_arg_list(p)
            }
        } else if stage1_fmt_a_is_op(p, "(") then {
            stage1_fmt_a_parse_arg_list(p)
        } else if stage1_fmt_a_is_op(p, "[") then {
            stage1_fmt_a_adv(p)
            stage1_fmt_a_parse_index_or_slice(p)
        } else {
            fmt_loop = false
        }
    }
}

function stage1_fmt_a_parse_index_or_slice(mutable p: Stage1FmtAnnotState) {
    if stage1_fmt_a_is_op(p, ":") then {
        stage1_fmt_a_adv(p)
        stage1_fmt_a_expect_op(p, "]")
    } else if stage1_fmt_a_is_kw(p, "from") then {
        stage1_fmt_a_adv(p)
        stage1_fmt_a_parse_bitor(p)
        if stage1_fmt_a_accept_kw(p, "until") then {
            stage1_fmt_a_parse_bitor(p)
        } else if stage1_fmt_a_accept_kw(p, "through") then {
            stage1_fmt_a_parse_bitor(p)
        }
        stage1_fmt_a_expect_op(p, "]")
    } else if stage1_fmt_a_is_kw(p, "until") then {
        stage1_fmt_a_adv(p)
        stage1_fmt_a_parse_bitor(p)
        stage1_fmt_a_expect_op(p, "]")
    } else if stage1_fmt_a_is_kw(p, "through") then {
        stage1_fmt_a_adv(p)
        stage1_fmt_a_parse_bitor(p)
        stage1_fmt_a_expect_op(p, "]")
    } else {
        stage1_fmt_a_parse_bitor(p)
        stage1_fmt_a_expect_op(p, "]")
    }
}

function stage1_fmt_a_named_label_at(p: Stage1FmtAnnotState, n: integer) -> boolean {
    let t = stage1_fmt_a_peek_n(p, n)
    let nxt = stage1_fmt_a_peek_n(p, n + 1)
    let is_name = stage1_fmt_kind_is_ident(t.kind) or stage1_fmt_kind_kw_or(t.kind, "") != ""
    return is_name and stage1_fmt_kind_is_op(nxt.kind, ":")
}

function stage1_fmt_a_parse_arg_list(mutable p: Stage1FmtAnnotState) {
    stage1_fmt_a_expect_op(p, "(")
    if not (stage1_fmt_a_is_op(p, ")")) then {
        let mutable fmt_loop = true
        while fmt_loop {
            if stage1_fmt_a_is_op(p, ")") then {
                fmt_loop = false
            } else {
                if stage1_fmt_a_named_label_at(p, 0) then {
                    stage1_fmt_a_adv(p)
                    stage1_fmt_a_adv(p)
                }
                stage1_fmt_a_parse_expr(p)
                if stage1_fmt_a_accept_op(p, ",") then {
                    if stage1_fmt_a_is_op(p, ")") then {
                        fmt_loop = false
                    }
                } else {
                    fmt_loop = false
                }
            }
        }
    }
    stage1_fmt_a_expect_op(p, ")")
}

function stage1_fmt_a_parse_asm_string(mutable p: Stage1FmtAnnotState) {
    let t = stage1_fmt_a_peek(p)
    when t.kind is {
        Stage1TokenKind.raw_string_literal(value: _) => {
            stage1_fmt_a_adv(p)
        }
        Stage1TokenKind.string_literal(fragments: _) => {
            stage1_fmt_a_adv(p)
        }
        _ => {
            stage1_fmt_a_fail(p, "expected an assembly template string")
        }
    }
}

function stage1_fmt_a_parse_asm_operands(mutable p: Stage1FmtAnnotState) {
    stage1_fmt_a_expect_op(p, "[")
    if not (stage1_fmt_a_is_op(p, "]")) then {
        let mutable fmt_loop = true
        while fmt_loop {
            if stage1_fmt_a_is_op(p, "]") then {
                fmt_loop = false
            } else {
                stage1_fmt_a_expect_op(p, "[")
                stage1_fmt_a_parse_asm_string(p)
                stage1_fmt_a_expect_op(p, ",")
                stage1_fmt_a_parse_expr(p)
                stage1_fmt_a_expect_op(p, "]")
                if stage1_fmt_a_accept_op(p, ",") then {
                    if stage1_fmt_a_is_op(p, "]") then {
                        fmt_loop = false
                    }
                } else {
                    fmt_loop = false
                }
            }
        }
    }
    stage1_fmt_a_expect_op(p, "]")
}

function stage1_fmt_a_parse_asm_clobbers(mutable p: Stage1FmtAnnotState) {
    stage1_fmt_a_expect_op(p, "[")
    if not (stage1_fmt_a_is_op(p, "]")) then {
        let mutable fmt_loop = true
        while fmt_loop {
            if stage1_fmt_a_is_op(p, "]") then {
                fmt_loop = false
            } else {
                stage1_fmt_a_parse_asm_string(p)
                if stage1_fmt_a_accept_op(p, ",") then {
                    if stage1_fmt_a_is_op(p, "]") then {
                        fmt_loop = false
                    }
                } else {
                    fmt_loop = false
                }
            }
        }
    }
    stage1_fmt_a_expect_op(p, "]")
}

function stage1_fmt_a_parse_inline_asm(mutable p: Stage1FmtAnnotState) {
    stage1_fmt_a_expect_op(p, "(")
    stage1_fmt_a_parse_asm_string(p)
    while stage1_fmt_a_accept_op(p, ",") {
        if not (stage1_fmt_a_is_op(p, ")")) then {
            let t = stage1_fmt_a_peek(p)
            let nxt = stage1_fmt_a_peek_n(p, 1)
            let name = stage1_fmt_kind_ident_or(t.kind, "")
            if (name == "outputs" or name == "inputs" or name == "clobbers") and stage1_fmt_kind_is_op(nxt.kind, ":") then {
                stage1_fmt_a_adv(p)
                stage1_fmt_a_adv(p)
                if name == "outputs" or name == "inputs" then {
                    stage1_fmt_a_parse_asm_operands(p)
                } else {
                    stage1_fmt_a_parse_asm_clobbers(p)
                }
            } else {
                stage1_fmt_a_fail(p, "expected outputs/inputs/clobbers in inline asm")
            }
        }
    }
    stage1_fmt_a_expect_op(p, ")")
}

function stage1_fmt_a_parse_primary(mutable p: Stage1FmtAnnotState) {
    let t = stage1_fmt_a_peek(p)
    when t.kind is {
        Stage1TokenKind.integer_literal(value: _) => { stage1_fmt_a_adv(p) }
        Stage1TokenKind.float_literal(value: _) => { stage1_fmt_a_adv(p) }
        Stage1TokenKind.character_literal(value: _) => { stage1_fmt_a_adv(p) }
        Stage1TokenKind.string_literal(fragments: _) => { stage1_fmt_a_adv(p) }
        Stage1TokenKind.raw_string_literal(value: _) => { stage1_fmt_a_adv(p) }
        Stage1TokenKind.keyword(name: k) => {
            if k == "true" or k == "false" or k == "none" or k == "self" then {
                stage1_fmt_a_adv(p)
            } else if k == "function" then {
                stage1_fmt_a_adv(p)
                stage1_fmt_a_parse_function_tail(p)
            } else if k == "asm" or k == "naked_asm" then {
                stage1_fmt_a_adv(p)
                stage1_fmt_a_parse_inline_asm(p)
            } else {
                stage1_fmt_a_fail(p, "expected an expression")
            }
        }
        Stage1TokenKind.identifier(name: name) => {
            if name == "Channel" and stage1_fmt_kind_is_op(stage1_fmt_a_peek_n(p, 1).kind, "<") then {
                stage1_fmt_a_adv(p)
                stage1_fmt_a_expect_generic_lt(p)
                let n1 = stage1_fmt_a_peek(p)
                let n2 = stage1_fmt_a_peek_n(p, 1)
                let dir = stage1_fmt_kind_ident_or(n1.kind, "")
                if (dir == "send" or dir == "receive") and stage1_fmt_kind_is_op(n2.kind, ":") then {
                    stage1_fmt_a_adv(p)
                    stage1_fmt_a_adv(p)
                }
                stage1_fmt_a_parse_type(p)
                stage1_fmt_a_expect_gt(p)
                stage1_fmt_a_expect_op(p, "(")
                stage1_fmt_a_expect_op(p, ")")
            } else {
                stage1_fmt_a_adv(p)
            }
        }
        Stage1TokenKind.operator(text: op) => {
            if op == "(" then {
                stage1_fmt_a_adv(p)
                if stage1_fmt_a_accept_op(p, ")") then {
                } else {
                    let saved_stop = p.stop_is
                    p.stop_is = false
                    stage1_fmt_a_parse_expr(p)
                    p.stop_is = saved_stop
                    if stage1_fmt_a_accept_op(p, ",") then {
                        let mutable fmt_loop = true
                        while fmt_loop {
                            if stage1_fmt_a_is_op(p, ")") then {
                                fmt_loop = false
                            } else {
                                stage1_fmt_a_parse_expr(p)
                                if not (stage1_fmt_a_accept_op(p, ",")) then {
                                    fmt_loop = false
                                }
                            }
                        }
                        stage1_fmt_a_expect_op(p, ")")
                    } else {
                        stage1_fmt_a_expect_op(p, ")")
                    }
                }
            } else if op == "[" then {
                stage1_fmt_a_adv(p)
                if not (stage1_fmt_a_is_op(p, "]")) then {
                    let mutable fmt_loop = true
                    while fmt_loop {
                        if stage1_fmt_a_is_op(p, "]") then {
                            fmt_loop = false
                        } else {
                            stage1_fmt_a_parse_expr(p)
                            if stage1_fmt_a_accept_op(p, ",") then {
                                if stage1_fmt_a_is_op(p, "]") then {
                                    fmt_loop = false
                                }
                            } else {
                                fmt_loop = false
                            }
                        }
                    }
                }
                stage1_fmt_a_expect_op(p, "]")
            } else if op == "{{" then {
                let idx = p.ai
                p.ann[idx].brace_kind = Option.some(value: Stage1FmtBraceKind.fb_map)
                stage1_fmt_a_adv(p)
                stage1_fmt_a_skip_seps(p)
                if not (stage1_fmt_a_is_op(p, "}}")) then {
                    let mutable fmt_loop = true
                    while fmt_loop {
                        if stage1_fmt_a_is_op(p, "}}") then {
                            fmt_loop = false
                        } else {
                            stage1_fmt_a_parse_expr(p)
                            stage1_fmt_a_expect_op(p, ":")
                            stage1_fmt_a_parse_expr(p)
                            stage1_fmt_a_skip_seps(p)
                            if stage1_fmt_a_accept_op(p, ",") then {
                                stage1_fmt_a_skip_seps(p)
                            } else {
                                fmt_loop = false
                            }
                        }
                    }
                }
                stage1_fmt_a_expect_op(p, "}}")
            } else {
                stage1_fmt_a_fail(p, "expected an expression")
            }
        }
        _ => {
            stage1_fmt_a_fail(p, "expected an expression")
        }
    }
}

function stage1_fmt_a_parse_binding(mutable p: Stage1FmtAnnotState) {
    let t = stage1_fmt_a_peek(p)
    when t.kind is {
        Stage1TokenKind.identifier(name: _) => {
            stage1_fmt_a_adv(p)
        }
        Stage1TokenKind.underscore => {
            stage1_fmt_a_adv(p)
        }
        Stage1TokenKind.operator(text: op) => {
            if op == "(" then {
                stage1_fmt_a_adv(p)
                if stage1_fmt_a_accept_op(p, ")") then {
                    stage1_fmt_a_fail(p, "empty tuple binding")
                }
                stage1_fmt_a_parse_binding(p)
                if not (stage1_fmt_a_accept_op(p, ",")) then {
                    stage1_fmt_a_expect_op(p, ")")
                } else {
                    let mutable fmt_loop = true
                    while fmt_loop {
                        if stage1_fmt_a_is_op(p, ")") then {
                            fmt_loop = false
                        } else {
                            stage1_fmt_a_parse_binding(p)
                            if not (stage1_fmt_a_accept_op(p, ",")) then {
                                fmt_loop = false
                            }
                        }
                    }
                    stage1_fmt_a_expect_op(p, ")")
                }
            } else {
                stage1_fmt_a_fail(p, "expected a binding")
            }
        }
        _ => {
            stage1_fmt_a_fail(p, "expected a binding")
        }
    }
}

function stage1_fmt_a_parse_pattern(mutable p: Stage1FmtAnnotState) {
    let t = stage1_fmt_a_peek(p)
    when t.kind is {
        Stage1TokenKind.underscore => { stage1_fmt_a_adv(p) }
        Stage1TokenKind.integer_literal(value: _) => { stage1_fmt_a_adv(p) }
        Stage1TokenKind.float_literal(value: _) => { stage1_fmt_a_adv(p) }
        Stage1TokenKind.character_literal(value: _) => { stage1_fmt_a_adv(p) }
        Stage1TokenKind.string_literal(fragments: _) => { stage1_fmt_a_adv(p) }
        Stage1TokenKind.raw_string_literal(value: _) => { stage1_fmt_a_adv(p) }
        Stage1TokenKind.keyword(name: k) => {
            if k == "true" or k == "false" or k == "none" then {
                stage1_fmt_a_adv(p)
            } else if k == "type" then {
                stage1_fmt_a_adv(p)
                stage1_fmt_a_parse_type(p)
                if stage1_fmt_a_accept_kw(p, "named") then {
                    stage1_fmt_a_expect_ident(p)
                }
            } else {
                stage1_fmt_a_fail(p, "expected a pattern")
            }
        }
        Stage1TokenKind.operator(text: op) => {
            if op == "(" then {
                stage1_fmt_a_adv(p)
                if stage1_fmt_a_accept_op(p, ")") then {
                    stage1_fmt_a_fail(p, "empty pattern")
                }
                stage1_fmt_a_parse_pattern(p)
                if not (stage1_fmt_a_accept_op(p, ",")) then {
                    stage1_fmt_a_expect_op(p, ")")
                } else {
                    let mutable fmt_loop = true
                    while fmt_loop {
                        if stage1_fmt_a_is_op(p, ")") then {
                            fmt_loop = false
                        } else {
                            stage1_fmt_a_parse_pattern(p)
                            if not (stage1_fmt_a_accept_op(p, ",")) then {
                                fmt_loop = false
                            }
                        }
                    }
                    stage1_fmt_a_expect_op(p, ")")
                }
            } else {
                stage1_fmt_a_fail(p, "expected a pattern")
            }
        }
        Stage1TokenKind.identifier(name: _) => {
            stage1_fmt_a_adv(p)
            if stage1_fmt_a_is_op(p, ".") then {
                while stage1_fmt_a_accept_op(p, ".") {
                    stage1_fmt_a_expect_member_name(p)
                }
                if stage1_fmt_a_is_op(p, "(") then {
                    stage1_fmt_a_parse_pattern_args(p)
                }
            } else if stage1_fmt_a_is_op(p, "(") then {
                stage1_fmt_a_parse_pattern_args(p)
            }
        }
        _ => {
            stage1_fmt_a_fail(p, "expected a pattern")
        }
    }
}

function stage1_fmt_a_parse_pattern_args(mutable p: Stage1FmtAnnotState) {
    stage1_fmt_a_expect_op(p, "(")
    if not (stage1_fmt_a_is_op(p, ")")) then {
        let mutable fmt_loop = true
        while fmt_loop {
            if stage1_fmt_a_is_op(p, ")") then {
                fmt_loop = false
            } else {
                if stage1_fmt_a_named_label_at(p, 0) then {
                    stage1_fmt_a_adv(p)
                    stage1_fmt_a_adv(p)
                }
                stage1_fmt_a_parse_pattern(p)
                if stage1_fmt_a_accept_op(p, ",") then {
                    if stage1_fmt_a_is_op(p, ")") then {
                        fmt_loop = false
                    }
                } else {
                    fmt_loop = false
                }
            }
        }
    }
    stage1_fmt_a_expect_op(p, ")")
}

function stage1_fmt_a_parse_param_list(mutable p: Stage1FmtAnnotState) {
    stage1_fmt_a_expect_op(p, "(")
    if not (stage1_fmt_a_is_op(p, ")")) then {
        let mutable fmt_loop = true
        while fmt_loop {
            if stage1_fmt_a_is_op(p, ")") then {
                fmt_loop = false
            } else {
                stage1_fmt_a_accept_kw(p, "mutable")
                if stage1_fmt_a_accept_kw(p, "self") then {
                } else {
                    stage1_fmt_a_expect_ident(p)
                    stage1_fmt_a_expect_op(p, ":")
                    stage1_fmt_a_parse_type(p)
                    if stage1_fmt_a_accept_op(p, "=") then {
                        stage1_fmt_a_parse_expr(p)
                    }
                }
                if stage1_fmt_a_accept_op(p, ",") then {
                    if stage1_fmt_a_is_op(p, ")") then {
                        fmt_loop = false
                    }
                } else {
                    fmt_loop = false
                }
            }
        }
    }
    stage1_fmt_a_expect_op(p, ")")
}

function stage1_fmt_a_parse_function_tail(mutable p: Stage1FmtAnnotState) {
    stage1_fmt_a_parse_param_list(p)
    if stage1_fmt_a_accept_op(p, "->") then {
        stage1_fmt_a_parse_type(p)
    }
    stage1_fmt_a_parse_where_clause(p)
    stage1_fmt_a_parse_block(p)
}

function stage1_fmt_a_parse_block(mutable p: Stage1FmtAnnotState) {
    stage1_fmt_a_expect_block_open(p, Stage1FmtBraceKind.fb_block)
    stage1_fmt_a_skip_seps(p)
    let mutable fmt_loop = true
    while fmt_loop {
        if stage1_fmt_a_accept_op(p, "}}") then {
            fmt_loop = false
        } else if stage1_fmt_kind_is_eof(stage1_fmt_a_peek(p).kind) then {
            stage1_fmt_a_fail(p, "unclosed block")
        } else {
            stage1_fmt_a_parse_stmt(p)
            let tk = stage1_fmt_a_peek(p).kind
            if stage1_fmt_kind_is_eof(tk) or stage1_fmt_kind_is_op(tk, "}}") then {
            } else {
                let n = stage1_fmt_a_skip_seps(p)
                if n == 0 then {
                    stage1_fmt_a_fail(p, "expected a statement separator")
                }
            }
        }
    }
}

function stage1_fmt_a_parse_if(mutable p: Stage1FmtAnnotState) {
    stage1_fmt_a_expect_kw(p, "if")
    stage1_fmt_a_parse_expr(p)
    stage1_fmt_a_expect_kw(p, "then")
    stage1_fmt_a_parse_block(p)
    if stage1_fmt_a_accept_kw(p, "else") then {
        if stage1_fmt_a_is_kw(p, "if") then {
            stage1_fmt_a_parse_if(p)
        } else {
            stage1_fmt_a_parse_block(p)
        }
    }
}

function stage1_fmt_a_parse_for_name(mutable p: Stage1FmtAnnotState) {
    if stage1_fmt_a_is_ident(p) or stage1_fmt_a_is_underscore(p) then {
        stage1_fmt_a_adv(p)
    } else {
        stage1_fmt_a_fail(p, "expected a loop binding")
    }
}

function stage1_fmt_a_parse_stmt(mutable p: Stage1FmtAnnotState) {
    let t = stage1_fmt_a_peek(p)
    let kw = stage1_fmt_kind_kw_or(t.kind, "")
    if kw == "let" then {
        stage1_fmt_a_adv(p)
        stage1_fmt_a_accept_kw(p, "mutable")
        stage1_fmt_a_parse_binding(p)
        if stage1_fmt_a_accept_op(p, ":") then {
            stage1_fmt_a_parse_type(p)
        }
        stage1_fmt_a_expect_op(p, "=")
        stage1_fmt_a_parse_expr(p)
    } else if kw == "if" then {
        stage1_fmt_a_parse_if(p)
    } else if kw == "while" then {
        stage1_fmt_a_adv(p)
        stage1_fmt_a_parse_expr(p)
        stage1_fmt_a_parse_block(p)
    } else if kw == "loop" then {
        stage1_fmt_a_adv(p)
        stage1_fmt_a_parse_block(p)
    } else if kw == "for" then {
        stage1_fmt_a_adv(p)
        stage1_fmt_a_parse_for_name(p)
        if stage1_fmt_a_accept_op(p, ",") then {
            stage1_fmt_a_parse_for_name(p)
        }
        stage1_fmt_a_expect_kw(p, "in")
        stage1_fmt_a_parse_expr(p)
        stage1_fmt_a_parse_block(p)
    } else if kw == "when" then {
        stage1_fmt_a_adv(p)
        let saved_stop = p.stop_is
        p.stop_is = true
        stage1_fmt_a_parse_expr(p)
        p.stop_is = saved_stop
        stage1_fmt_a_expect_kw(p, "is")
        stage1_fmt_a_expect_block_open(p, Stage1FmtBraceKind.fb_block)
        stage1_fmt_a_skip_seps(p)
        let mutable fmt_loop = true
        while fmt_loop {
            if stage1_fmt_a_accept_op(p, "}}") then {
                fmt_loop = false
            } else if stage1_fmt_kind_is_eof(stage1_fmt_a_peek(p).kind) then {
                stage1_fmt_a_fail(p, "unclosed when block")
            } else {
                stage1_fmt_a_parse_pattern(p)
                let mutable pat_loop = true
                while pat_loop and stage1_fmt_a_accept_op(p, ",") {
                    if stage1_fmt_a_is_kw(p, "if") or stage1_fmt_a_is_op(p, "=>") then {
                        pat_loop = false
                    } else {
                        stage1_fmt_a_parse_pattern(p)
                    }
                }
                if stage1_fmt_a_accept_kw(p, "if") then {
                    stage1_fmt_a_parse_expr(p)
                }
                stage1_fmt_a_expect_op(p, "=>")
                stage1_fmt_a_parse_block(p)
                let tk = stage1_fmt_a_peek(p).kind
                if stage1_fmt_kind_is_eof(tk) or stage1_fmt_kind_is_op(tk, "}}") then {
                } else {
                    let n = stage1_fmt_a_skip_seps(p)
                    if n == 0 then {
                        stage1_fmt_a_fail(p, "expected a when arm separator")
                    }
                }
            }
        }
    } else if kw == "break" or kw == "continue" then {
        stage1_fmt_a_adv(p)
        if stage1_fmt_a_is_ident(p) then {
            stage1_fmt_a_adv(p)
        }
    } else if kw == "return" then {
        stage1_fmt_a_adv(p)
        let tk = stage1_fmt_a_peek(p).kind
        if not (stage1_fmt_kind_is_sep(tk) or stage1_fmt_kind_is_op(tk, "}}") or stage1_fmt_kind_is_eof(tk)) then {
            stage1_fmt_a_parse_expr(p)
        }
    } else if kw == "throw" then {
        stage1_fmt_a_adv(p)
        stage1_fmt_a_parse_expr(p)
    } else if kw == "try" then {
        stage1_fmt_a_adv(p)
        stage1_fmt_a_parse_block(p)
        let mutable fmt_loop = true
        while fmt_loop {
            if stage1_fmt_a_is_kw(p, "catch") then {
                stage1_fmt_a_adv(p)
                if not (stage1_fmt_a_is_op(p, "{{")) then {
                    if stage1_fmt_a_is_ident(p) then {
                        stage1_fmt_a_adv(p)
                    } else if stage1_fmt_a_is_underscore(p) then {
                        stage1_fmt_a_adv(p)
                    }
                    if stage1_fmt_a_accept_op(p, ":") then {
                        stage1_fmt_a_parse_type(p)
                    }
                }
                stage1_fmt_a_parse_block(p)
            } else if stage1_fmt_a_is_kw(p, "finally") then {
                stage1_fmt_a_adv(p)
                stage1_fmt_a_parse_block(p)
                fmt_loop = false
            } else {
                fmt_loop = false
            }
        }
    } else if kw == "concurrently" then {
        stage1_fmt_a_adv(p)
        stage1_fmt_a_parse_block(p)
    } else if kw == "wait" then {
        stage1_fmt_a_adv(p)
        stage1_fmt_a_expect_kw(p, "for")
        stage1_fmt_a_expect_kw(p, "any")
        stage1_fmt_a_expect_block_open(p, Stage1FmtBraceKind.fb_block)
        stage1_fmt_a_skip_seps(p)
        let mutable fmt_loop = true
        while fmt_loop {
            if stage1_fmt_a_accept_op(p, "}}") then {
                fmt_loop = false
            } else if stage1_fmt_kind_is_eof(stage1_fmt_a_peek(p).kind) then {
                stage1_fmt_a_fail(p, "unclosed wait for any block")
            } else {
                if stage1_fmt_a_accept_kw(p, "let") then {
                    stage1_fmt_a_parse_pattern(p)
                    stage1_fmt_a_expect_op(p, "=")
                }
                stage1_fmt_a_parse_expr(p)
                stage1_fmt_a_expect_op(p, "=>")
                stage1_fmt_a_parse_block(p)
                let tk = stage1_fmt_a_peek(p).kind
                if stage1_fmt_kind_is_eof(tk) or stage1_fmt_kind_is_op(tk, "}}") then {
                } else {
                    let n = stage1_fmt_a_skip_seps(p)
                    if n == 0 then {
                        stage1_fmt_a_fail(p, "expected a wait clause separator")
                    }
                }
            }
        }
    } else {
        let mutable labeled = false
        if kw == "" and stage1_fmt_kind_is_ident(t.kind) and stage1_fmt_kind_is_op(stage1_fmt_a_peek_n(p, 1).kind, ":") then {
            let n2 = stage1_fmt_a_peek_n(p, 2)
            let k2 = stage1_fmt_kind_kw_or(n2.kind, "")
            if k2 == "while" or k2 == "loop" or k2 == "for" then {
                stage1_fmt_a_adv(p)
                stage1_fmt_a_adv(p)
                stage1_fmt_a_parse_stmt(p)
                labeled = true
            } else {
                stage1_fmt_a_fail(p, "label before non-loop")
                labeled = true
            }
        }
        if not labeled then {
            stage1_fmt_a_parse_expr(p)
            let nxt = stage1_fmt_a_peek(p)
            when nxt.kind is {
                Stage1TokenKind.operator(text: op) => {
                    if op == "=" or op == "+=" or op == "-=" or op == "*=" or op == "/=" or op == "%=" or op == "&=" or op == "|=" or op == "^=" or op == "<<=" or op == ">>=" then {
                        stage1_fmt_a_adv(p)
                        stage1_fmt_a_parse_expr(p)
                    }
                }
                _ => { }
            }
        }
    }
}

function stage1_fmt_a_parse_function_decl(mutable p: Stage1FmtAnnotState) {
    stage1_fmt_a_expect_kw(p, "function")
    stage1_fmt_a_expect_member_name(p)
    stage1_fmt_a_parse_type_params(p)
    stage1_fmt_a_parse_function_tail(p)
}

function stage1_fmt_a_parse_record_decl(mutable p: Stage1FmtAnnotState) {
    stage1_fmt_a_expect_kw(p, "record")
    stage1_fmt_a_expect_ident(p)
    stage1_fmt_a_parse_type_params(p)
    stage1_fmt_a_parse_where_clause(p)
    stage1_fmt_a_expect_block_open(p, Stage1FmtBraceKind.fb_record)
    stage1_fmt_a_skip_seps_and_commas(p, true)
    let mutable fmt_loop = true
    while fmt_loop {
        if stage1_fmt_a_accept_op(p, "}}") then {
            fmt_loop = false
        } else if stage1_fmt_kind_is_eof(stage1_fmt_a_peek(p).kind) then {
            stage1_fmt_a_fail(p, "unclosed record")
        } else if stage1_fmt_a_is_kw(p, "function") then {
            stage1_fmt_a_parse_function_decl(p)
            stage1_fmt_a_mark_member_end(p)
            stage1_fmt_a_skip_seps_and_commas(p, true)
        } else {
            stage1_fmt_a_expect_member_name(p)
            stage1_fmt_a_expect_op(p, ":")
            stage1_fmt_a_parse_type(p)
            stage1_fmt_a_mark_member_end(p)
            stage1_fmt_a_skip_seps_and_commas(p, true)
        }
    }
}

function stage1_fmt_a_parse_choice_decl(mutable p: Stage1FmtAnnotState) {
    stage1_fmt_a_expect_kw(p, "choice")
    stage1_fmt_a_expect_ident(p)
    stage1_fmt_a_parse_type_params(p)
    stage1_fmt_a_parse_where_clause(p)
    stage1_fmt_a_expect_block_open(p, Stage1FmtBraceKind.fb_choice)
    stage1_fmt_a_skip_seps_and_commas(p, true)
    let mutable fmt_loop = true
    while fmt_loop {
        if stage1_fmt_a_accept_op(p, "}}") then {
            fmt_loop = false
        } else if stage1_fmt_kind_is_eof(stage1_fmt_a_peek(p).kind) then {
            stage1_fmt_a_fail(p, "unclosed choice")
        } else {
            stage1_fmt_a_expect_member_name(p)
            if stage1_fmt_a_accept_op(p, "(") then {
                stage1_fmt_a_skip_seps_and_commas(p, false)
                while not (stage1_fmt_a_is_op(p, ")")) {
                    if stage1_fmt_kind_is_eof(stage1_fmt_a_peek(p).kind) then {
                        stage1_fmt_a_fail(p, "unclosed variant fields")
                    }
                    stage1_fmt_a_expect_member_name(p)
                    stage1_fmt_a_expect_op(p, ":")
                    stage1_fmt_a_parse_type(p)
                    stage1_fmt_a_skip_seps_and_commas(p, false)
                }
                stage1_fmt_a_expect_op(p, ")")
            }
            stage1_fmt_a_mark_member_end(p)
            stage1_fmt_a_skip_seps_and_commas(p, true)
        }
    }
}

function stage1_fmt_a_parse_interface_decl(mutable p: Stage1FmtAnnotState) {
    stage1_fmt_a_expect_kw(p, "interface")
    stage1_fmt_a_expect_ident(p)
    stage1_fmt_a_parse_type_params(p)
    stage1_fmt_a_parse_where_clause(p)
    stage1_fmt_a_expect_block_open(p, Stage1FmtBraceKind.fb_interface)
    stage1_fmt_a_skip_seps_and_commas(p, true)
    while not (stage1_fmt_a_is_op(p, "}}")) {
        if stage1_fmt_kind_is_eof(stage1_fmt_a_peek(p).kind) then {
            stage1_fmt_a_fail(p, "unclosed interface")
        }
        stage1_fmt_a_expect_kw(p, "function")
        stage1_fmt_a_expect_member_name(p)
        stage1_fmt_a_parse_type_params(p)
        stage1_fmt_a_parse_param_list(p)
        if stage1_fmt_a_accept_op(p, "->") then {
            stage1_fmt_a_parse_type(p)
        }
        stage1_fmt_a_parse_where_clause(p)
        stage1_fmt_a_mark_member_end(p)
        stage1_fmt_a_skip_seps_and_commas(p, true)
    }
    stage1_fmt_a_expect_op(p, "}}")
}

function stage1_fmt_a_parse_top_decl(mutable p: Stage1FmtAnnotState) {
    stage1_fmt_a_accept_kw(p, "export")
    let is_naked = stage1_fmt_a_accept_kw(p, "naked")
    if is_naked then {
        if not (stage1_fmt_a_is_kw(p, "function")) then {
            stage1_fmt_a_fail(p, "naked must precede function")
        }
        stage1_fmt_a_parse_function_decl(p)
    } else {
        let t = stage1_fmt_a_peek(p)
        let kw = stage1_fmt_kind_kw_or(t.kind, "")
        if kw == "module" then {
            stage1_fmt_a_adv(p)
            stage1_fmt_a_expect_ident(p)
        } else if kw == "import" then {
            stage1_fmt_a_adv(p)
            let first = stage1_fmt_a_peek(p)
            if stage1_fmt_kind_is_ident(first.kind) then {
                stage1_fmt_a_adv(p)
                while stage1_fmt_a_is_op(p, ".") or stage1_fmt_a_is_op(p, "/") {
                    stage1_fmt_a_adv(p)
                    stage1_fmt_a_expect_member_name(p)
                }
            } else if stage1_fmt_kind_is_op(first.kind, "") then {
                stage1_fmt_a_fail(p, "expected an import path")
            } else {
                let mutable is_str = false
                when first.kind is {
                    Stage1TokenKind.string_literal(fragments: _) => { is_str = true }
                    _ => { }
                }
                if is_str then {
                    stage1_fmt_a_adv(p)
                } else {
                    stage1_fmt_a_fail(p, "expected an import path")
                }
            }
            if stage1_fmt_a_accept_kw(p, "as") then {
                stage1_fmt_a_expect_member_name(p)
            }
        } else if kw == "function" then {
            stage1_fmt_a_parse_function_decl(p)
        } else if kw == "record" then {
            stage1_fmt_a_parse_record_decl(p)
        } else if kw == "choice" then {
            stage1_fmt_a_parse_choice_decl(p)
        } else if kw == "interface" then {
            stage1_fmt_a_parse_interface_decl(p)
        } else if kw == "newtype" or kw == "alias" then {
            stage1_fmt_a_adv(p)
            stage1_fmt_a_expect_ident(p)
            stage1_fmt_a_parse_type_params(p)
            stage1_fmt_a_expect_op(p, "=")
            stage1_fmt_a_parse_type(p)
        } else if kw == "constant" then {
            stage1_fmt_a_adv(p)
            stage1_fmt_a_expect_ident(p)
            if stage1_fmt_a_accept_op(p, ":") then {
                stage1_fmt_a_parse_type(p)
            }
            stage1_fmt_a_expect_op(p, "=")
            stage1_fmt_a_parse_expr(p)
        } else if kw == "asm" then {
            stage1_fmt_a_adv(p)
            stage1_fmt_a_expect_op(p, "(")
            stage1_fmt_a_parse_asm_string(p)
            stage1_fmt_a_expect_op(p, ")")
        } else {
            stage1_fmt_a_fail(p, "expected a top-level declaration")
        }
    }
}

function stage1_fmt_annotate_tokens(tokens: [Stage1Token]) -> [Stage1FmtAnnot] {
    let mutable wrappers: [Stage1FmtATok] = []
    let mutable anns: [Stage1FmtAnnot] = []
    let mutable i = 0
    while i < tokens.length() {
        let t = tokens[i]
        wrappers.push(Stage1FmtATok(tok: t, kind: t.kind))
        anns.push(Stage1FmtAnnot(
            brace_kind: Option.none, generic: false, type_ctx: false,
            member_end: false, member_sep: false))
        i += 1
    }
    let mutable p = Stage1FmtAnnotState(
        atoks: wrappers, an: wrappers.length(), ai: 0,
        stop_is: false, ann: anns)
    stage1_fmt_a_skip_seps(p)
    if stage1_fmt_a_is_kw(p, "module") then {
        stage1_fmt_a_adv(p)
        stage1_fmt_a_expect_ident(p)
        stage1_fmt_a_require_sep(p, "the module declaration")
    }
    stage1_fmt_a_skip_seps(p)
    while not (stage1_fmt_kind_is_eof(stage1_fmt_a_peek(p).kind)) {
        stage1_fmt_a_parse_top_decl(p)
        if not (stage1_fmt_kind_is_eof(stage1_fmt_a_peek(p).kind)) then {
            stage1_fmt_a_require_sep(p, "this declaration")
        }
        stage1_fmt_a_skip_seps(p)
    }
    return p.ann
}

// ---- atoms and printer state ---------------------------------------------

record Stage1FmtTokAtom {
    tok: Stage1Token,
    text: string,
    tidx: integer,
    t_line0: integer,
    t_line1: integer,
}

record Stage1FmtCmtAtom {
    cmt: Stage1LexComment,
    c_trail: boolean,
    c_next_same: boolean,
    c_own: boolean,
    c_break_after: boolean,
    c_line0: integer,
    c_line1: integer,
}

choice Stage1FmtAtom {
    fmt_atom_tok(value: Stage1FmtTokAtom),
    fmt_atom_sep(semi: boolean),
    fmt_atom_cmt(value: Stage1FmtCmtAtom),
}

choice Stage1FmtPart {
    fmt_part_tok(tok: Stage1Token, text: string, idx: integer, line0: integer, line1: integer, off: integer),
    fmt_part_sep(line: integer, off: integer, semi: boolean),
    fmt_part_cmt(cmt: Stage1LexComment, line0: integer, line1: integer),
}

record Stage1FmtPrevInfo {
    p_kind: Stage1TokenKind,
    p_text: string,
    p_generic: boolean,
    p_type: boolean,
    p_unary: boolean,
    p_after_dot: boolean,
}

choice Stage1FmtBlockKind {
    bk_block,
    bk_record,
    bk_choice,
    bk_interface,
}

choice Stage1FmtFrameKind {
    fmt_fk_block(kind: Stage1FmtBlockKind),
    fmt_fk_group(gkind: character),
}

record Stage1FmtFrame {
    fkind: Stage1FmtFrameKind,
    base: integer,
    multiline: boolean,
    empty: boolean,
    pending: boolean,
    fresh: boolean,
}

record Stage1FmtState {
    buf: StringBuilder,
    buf_len: integer,
    buf_last: integer,
    buf_last2: integer,
    indent: integer,
    at_line_start: boolean,
    saw: boolean,
    last_end_line: integer,
    cur_line_indent: integer,
    suppress_blank: boolean,
    pending_space: boolean,
    prev: Option<Stage1FmtPrevInfo>,
    frames: [Stage1FmtFrame],
    ann: [Stage1FmtAnnot],
    multi: [boolean],
    atoms: [Stage1FmtAtom],
    an: integer,
}

function stage1_fmt_part_off(part: Stage1FmtPart) -> integer {
    when part is {
        Stage1FmtPart.fmt_part_tok(tok: _, text: _, idx: _, line0: _, line1: _, off: off) => { return off }
        Stage1FmtPart.fmt_part_sep(line: _, off: off, semi: _) => { return off }
        Stage1FmtPart.fmt_part_cmt(cmt: c, line0: _, line1: _) => { return c.offset }
    }
    return 0
}

function stage1_fmt_part_line0(part: Stage1FmtPart) -> integer {
    when part is {
        Stage1FmtPart.fmt_part_tok(tok: _, text: _, idx: _, line0: l0, line1: _, off: _) => { return l0 }
        Stage1FmtPart.fmt_part_sep(line: l, off: _, semi: _) => { return l }
        Stage1FmtPart.fmt_part_cmt(cmt: _, line0: l0, line1: _) => { return l0 }
    }
    return 0
}

function stage1_fmt_part_line1(part: Stage1FmtPart) -> integer {
    when part is {
        Stage1FmtPart.fmt_part_tok(tok: _, text: _, idx: _, line0: _, line1: l1, off: _) => { return l1 }
        Stage1FmtPart.fmt_part_sep(line: l, off: _, semi: _) => { return l }
        Stage1FmtPart.fmt_part_cmt(cmt: _, line0: _, line1: l1) => { return l1 }
    }
    return 0
}

function stage1_fmt_sort_parts(items: [Stage1FmtPart]) -> [Stage1FmtPart] {
    let mutable copy: [Stage1FmtPart] = []
    let mutable i = 0
    while i < items.length() {
        copy.push(items[i])
        i += 1
    }
    let mutable index = 1
    while index < copy.length() {
        let value = copy[index]
        let off = stage1_fmt_part_off(value)
        let mutable cursor = index
        while cursor > 0 and off < stage1_fmt_part_off(copy[cursor - 1]) {
            copy[cursor] = copy[cursor - 1]
            cursor -= 1
        }
        copy[cursor] = value
        index += 1
    }
    return copy
}

function stage1_fmt_pos_key(line: integer, column: integer) -> string {
    return string(line) + ":" + string(column)
}

function stage1_fmt_build_atoms(
    src: string,
    tokens: [Stage1Token],
    spans: [Stage1LexTokenSpan],
    comments: [Stage1LexComment]) -> [Stage1FmtAtom] {    let mutable span_map: {string: Stage1LexTokenSpan} = {}
    let mutable si = 0
    while si < spans.length() {
        let sp = spans[si]
        let key = stage1_fmt_pos_key(sp.ts_token.line, sp.ts_token.column)
        span_map[key] = sp
        si += 1
    }
    let mutable parts: [Stage1FmtPart] = []
    let mutable idx = 0
    while idx < tokens.length() {
        let tok = tokens[idx]
        let is_eof = stage1_fmt_kind_is_eof(tok.kind)
        let is_sep = stage1_fmt_kind_is_sep(tok.kind)
        if is_eof then {
        } else if is_sep then {
            let key = stage1_fmt_pos_key(tok.line, tok.column)
            let mutable off = 0
            if key in span_map then {
                off = span_map[key].ts_start
            }
            let mutable semi = false
            if off < src.length() then {
                if src[off] == ';' then {
                    semi = true
                }
            }
            parts.push(Stage1FmtPart.fmt_part_sep(line: tok.line, off: off, semi: semi))
        } else {
            let key = stage1_fmt_pos_key(tok.line, tok.column)
            let mutable start = 0
            let mutable e = 0
            let mutable el = tok.line
            if key in span_map then {
                let sp = span_map[key]
                start = sp.ts_start
                e = sp.ts_end
                el = sp.ts_end_line
            }
            let mutable text = ""
            if e > start and e <= src.length() then {
                text = src[from start until e]
            }
            parts.push(Stage1FmtPart.fmt_part_tok(
                tok: tok, text: text, idx: idx,
                line0: tok.line, line1: el, off: start))
        }
        idx += 1
    }
    let mutable ci = 0
    while ci < comments.length() {
        let c = comments[ci]
        parts.push(Stage1FmtPart.fmt_part_cmt(cmt: c, line0: c.line, line1: c.cend_line))
        ci += 1
    }
    let sorted = stage1_fmt_sort_parts(parts)
    let mutable atoms: [Stage1FmtAtom] = []
    let mutable i = 0
    while i < sorted.length() {
        when sorted[i] is {
            Stage1FmtPart.fmt_part_tok(tok: tok, text: text, idx: tidx, line0: l0, line1: l1, off: _) => {
                atoms.push(Stage1FmtAtom.fmt_atom_tok(value: Stage1FmtTokAtom(
                    tok: tok, text: text, tidx: tidx, t_line0: l0, t_line1: l1)))
            }
            Stage1FmtPart.fmt_part_sep(line: _, off: _, semi: semi) => {
                atoms.push(Stage1FmtAtom.fmt_atom_sep(semi: semi))
            }
            Stage1FmtPart.fmt_part_cmt(cmt: cmt, line0: l0, line1: l1) => {
                let mutable prev_l1 = -1
                if i > 0 then {
                    prev_l1 = stage1_fmt_part_line1(sorted[i - 1])
                }
                let mutable next_l0 = -1
                if i + 1 < sorted.length() then {
                    next_l0 = stage1_fmt_part_line0(sorted[i + 1])
                }
                let c_trail = prev_l1 == l0
                let c_next_same = next_l0 == l1 and next_l0 != -1
                let c_own = (not c_trail) and (not c_next_same)
                let mutable c_break_after = true
                when cmt.ckind is {
                    Stage1LexCommentKind.block_comment => {
                        c_break_after = strings.contains(cmt.ctext, "\n") or not c_next_same
                    }
                    _ => {
                        c_break_after = true
                    }
                }
                atoms.push(Stage1FmtAtom.fmt_atom_cmt(value: Stage1FmtCmtAtom(
                    cmt: cmt, c_trail: c_trail, c_next_same: c_next_same,
                    c_own: c_own, c_break_after: c_break_after,
                    c_line0: l0, c_line1: l1)))
            }
        }
        i += 1
    }
    return atoms
}

function stage1_fmt_compute_group_multiline(tokens: [Stage1Token], atoms: [Stage1FmtAtom]) -> [boolean] {
    let mutable multi: [boolean] = []
    let mutable ti = 0
    while ti < tokens.length() {
        multi.push(false)
        ti += 1
    }
    let mutable stack: [integer] = []
    let mutable ai = 0
    while ai < atoms.length() {
        when atoms[ai] is {
            Stage1FmtAtom.fmt_atom_tok(value: t) => {
                let op = stage1_fmt_kind_op_or(t.tok.kind, "")
                if op == "(" or op == "[" or op == "{{" then {
                    stack.push(t.tidx)
                } else if op == ")" or op == "]" or op == "}}" then {
                    if stack.length() > 0 then {
                        stack.pop()
                    }
                }
            }
            Stage1FmtAtom.fmt_atom_cmt(value: c) => {
                let mutable triggers = true
                when c.cmt.ckind is {
                    Stage1LexCommentKind.block_comment => {
                        triggers = strings.contains(c.cmt.ctext, "\n") or not (c.c_trail and c.c_next_same)
                    }
                    _ => {
                        triggers = true
                    }
                }
                if triggers and stack.length() > 0 then {
                    let top = stack[stack.length() - 1]
                    if top >= 0 and top < multi.length() then {
                        multi[top] = true
                    }
                }
            }
            Stage1FmtAtom.fmt_atom_sep(semi: _) => { }
        }
        ai += 1
    }
    return multi
}

// ---- small string helpers ------------------------------------------------

function stage1_fmt_split_lines(s: string) -> [string] {
    let n = s.length()
    let mutable out: [string] = []
    if n == 0 then {
        out.push("")
        return out
    }
    let mutable start = 0
    let mutable i = 0
    while i < n {
        if s[i] == '\n' then {
            out.push(s[from start until i])
            i += 1
            start = i
        } else {
            i += 1
        }
    }
    out.push(s[from start until n])
    return out
}

function stage1_fmt_rtrim_horizontal(s: string) -> string {
    let mutable n = s.length()
    while n > 0 and (s[n - 1] == ' ' or s[n - 1] == '\t' or s[n - 1] == '\r') {
        n -= 1
    }
    if n == 0 then {
        return ""
    }
    return s[from 0 until n]
}

function stage1_fmt_ltrim_up_to(k: integer, s: string) -> string {
    let n = s.length()
    let mutable i = 0
    while i < n and i < k and (s[i] == ' ' or s[i] == '\t') {
        i += 1
    }
    return s[from i until n]
}

function stage1_fmt_last_newline_index(s: string) -> integer {
    let mutable i = s.length() - 1
    while i >= 0 {
        if s[i] == '\n' then {
            return i
        }
        i -= 1
    }
    return -1
}

// ---- writer primitives ---------------------------------------------------

function stage1_fmt_buf_append(mutable st: Stage1FmtState, text: string) {
    if text.length() == 0 then {
        return
    }
    st.buf.append(text)
    let n = text.length()
    let mutable i = 0
    while i < n {
        let code = text[i] as integer
        st.buf_last2 = st.buf_last
        st.buf_last = code
        st.buf_len += 1
        i += 1
    }
}

function stage1_fmt_buf_char(mutable st: Stage1FmtState, ch: character) {
    st.buf.append_char(ch)
    st.buf_last2 = st.buf_last
    st.buf_last = ch as integer
    st.buf_len += 1
}

function stage1_fmt_buf_repeat_space(mutable st: Stage1FmtState, count: integer) {
    let mutable i = 0
    while i < count {
        stage1_fmt_buf_char(st, ' ')
        i += 1
    }
}

function stage1_fmt_break_line(mutable st: Stage1FmtState) {
    if not st.at_line_start then {
        stage1_fmt_buf_char(st, '\n')
        st.at_line_start = true
    }
    st.pending_space = false
}

function stage1_fmt_ensure_blank(mutable st: Stage1FmtState) {
    if st.saw then {
        if not st.at_line_start then {
            stage1_fmt_break_line(st)
        }
        if st.buf_len >= 2 and st.buf_last == 10 and st.buf_last2 == 10 then {
        } else if st.buf_len >= 1 and st.buf_last == 10 then {
            stage1_fmt_buf_char(st, '\n')
        }
    }
}

function stage1_fmt_write_indent(mutable st: Stage1FmtState) {
    if st.at_line_start then {
        st.at_line_start = false
        st.cur_line_indent = st.indent
        let count = st.indent * 4
        let mutable i = 0
        while i < count {
            stage1_fmt_buf_char(st, ' ')
            i += 1
        }
    }
}

function stage1_fmt_write_text(mutable st: Stage1FmtState, s: string) {
    stage1_fmt_write_indent(st)
    stage1_fmt_buf_append(st, s)
    st.saw = true
    let k = stage1_fmt_last_newline_index(s)
    if k >= 0 then {
        st.at_line_start = k == s.length() - 1
    } else {
        st.at_line_start = false
    }
}

function stage1_fmt_emit_space(mutable st: Stage1FmtState) {
    if not st.at_line_start then {
        if st.buf_len > 0 then {
            if st.buf_last != 32 and st.buf_last != 10 then {
                stage1_fmt_buf_char(st, ' ')
            }
        }
    }
}

function stage1_fmt_begin_atom_line(mutable st: Stage1FmtState, force_break: boolean, line0: integer) {
    if force_break then {
        stage1_fmt_break_line(st)
    }
    if st.at_line_start and st.saw then {
        if not st.suppress_blank and line0 > st.last_end_line + 1 then {
            stage1_fmt_ensure_blank(st)
        }
        st.suppress_blank = false
    }
}

// ---- spacing decisions ---------------------------------------------------

function stage1_fmt_prev_kind_is_op(p: Stage1FmtPrevInfo, text: string) -> boolean {
    return stage1_fmt_kind_is_op(p.p_kind, text)
}

function stage1_fmt_compute_unary(pv: Option<Stage1FmtPrevInfo>) -> boolean {
    when pv is {
        Option.none => { return true }
        Option.some(value: p) => {
            when p.p_kind is {
                Stage1TokenKind.operator(text: s) => {
                    return not (s == ")" or s == "]" or s == "}}" or s == "." or (s == ">" and p.p_generic))
                }
                Stage1TokenKind.keyword(name: k) => {
                    if p.p_after_dot then {
                        return false
                    }
                    return not (k == "true" or k == "false" or k == "none" or k == "self")
                }
                _ => {
                    return false
                }
            }
        }
    }
    return false
}

function stage1_fmt_base_after_open_or_dot(p: Stage1FmtPrevInfo) -> boolean {
    if p.p_unary or p.p_text == "." or (p.p_generic and p.p_text == "<") then {
        return true
    }
    if stage1_fmt_prev_kind_is_op(p, "(") or stage1_fmt_prev_kind_is_op(p, "[") then {
        return true
    }
    return false
}

function stage1_fmt_base_need_space(p: Stage1FmtPrevInfo, cur_kind: Stage1TokenKind, cur_generic: boolean, cur_unary: boolean) -> boolean {
    let ptext = p.p_text
    let pop = stage1_fmt_kind_op_or(p.p_kind, "")
    let pkw = stage1_fmt_kind_kw_or(p.p_kind, "")
    let pid = stage1_fmt_kind_is_ident(p.p_kind)
    let punder = stage1_fmt_kind_is_underscore(p.p_kind)
    let mutable cur_op = ""
    let mutable cur_kw = ""
    when cur_kind is {
        Stage1TokenKind.operator(text: t) => { cur_op = t }
        Stage1TokenKind.keyword(name: k) => { cur_kw = k }
        _ => { }
    }
    if cur_op != "" then {
        if cur_op == ")" or cur_op == "]" or cur_op == "," or cur_op == ":" or cur_op == "." or cur_op == ";" then {
            return false
        }
        if cur_op == "(" then {
            if stage1_fmt_base_after_open_or_dot(p) then {
                return false
            }
            if pop == "(" or pop == "[" or pop == ")" or pop == "]" or pop == "}}" then {
                return false
            }
            if pop == ">" then {
                return not p.p_generic
            }
            if pop == ">>" then {
                return not p.p_generic
            }
            if pid or punder then {
                return false
            }
            if pkw != "" then {
                if p.p_after_dot then {
                    return false
                }
                if pkw == "asm" or pkw == "naked_asm" then {
                    return false
                }
                if pkw == "function" then {
                    return not p.p_type
                }
                if pkw == "self" or pkw == "true" or pkw == "false" or pkw == "none" then {
                    return false
                }
                return true
            }
            return true
        }
        if cur_op == "[" then {
            if stage1_fmt_base_after_open_or_dot(p) then {
                return false
            }
            if pop == "(" or pop == "[" or pop == ")" or pop == "]" or pop == "}}" then {
                return false
            }
            if pop == ">" or pop == ">>" then {
                return not p.p_generic
            }
            if pid or punder or stage1_fmt_kind_is_literal(p.p_kind) then {
                return false
            }
            if pkw != "" then {
                if p.p_after_dot then {
                    return false
                }
                if pkw == "self" or pkw == "true" or pkw == "false" or pkw == "none" then {
                    return false
                }
                return true
            }
            return true
        }
        if cur_op == "{{" then {
            if stage1_fmt_base_after_open_or_dot(p) then {
                return false
            }
            if pop == "(" or pop == "[" or pop == "{{" then {
                return false
            }
            return true
        }
        if (cur_op == "<" or cur_op == ">" or cur_op == ">>") and cur_generic then {
            return false
        }
        if (cur_op == "-" or cur_op == "+" or cur_op == "~") and cur_unary then {
            if ptext == "." or (p.p_generic and ptext == "<") then {
                return false
            }
            if pop == "(" or pop == "[" or pop == "{{" then {
                return false
            }
            return true
        }
        return true
    }
    if cur_kw != "" then {
        if p.p_unary or ptext == "." or (p.p_generic and ptext == "<") then {
            return false
        }
        if pop == "(" or pop == "[" or pop == "{{" then {
            return false
        }
        return true
    }
    if stage1_fmt_kind_is_value(cur_kind) then {
        if p.p_unary or ptext == "." or (p.p_generic and ptext == "<") then {
            return false
        }
        if pop == "(" or pop == "[" or pop == "{{" then {
            return false
        }
        return true
    }
    return false
}

function stage1_fmt_is_merge_op_char(ch: character) -> boolean {
    return ch == '+' or ch == '-' or ch == '*' or ch == '/' or ch == '%' or ch == '<' or ch == '>' or ch == '=' or ch == '&' or ch == '|' or ch == '^' or ch == '~' or ch == '!' or ch == ':' or ch == '.'
}

function stage1_fmt_would_merge(a: string, b: string) -> boolean {
    if a == "" or b == "" then {
        return false
    }
    let last = a[a.length() - 1]
    let first = b[0]
    if not (stage1_fmt_is_merge_op_char(last) and stage1_fmt_is_merge_op_char(first)) then {
        return false
    }
    if last == '/' and first == '/' then { return true }
    if last == '/' and first == '*' then { return true }
    if last == '-' and first == '>' then { return true }
    if last == '=' and first == '>' then { return true }
    if last == '=' and first == '=' then { return true }
    if last == '!' and first == '=' then { return true }
    if last == '<' and first == '=' then { return true }
    if last == '>' and first == '=' then { return true }
    if last == '&' and first == '&' then { return true }
    if last == '|' and first == '|' then { return true }
    if last == '+' and first == '+' then { return true }
    if last == '-' and first == '-' then { return true }
    if last == ':' and first == ':' then { return true }
    if last == ':' and first == '=' then { return true }
    if last == '.' and first == '.' then { return true }
    if last == '<' and first == '>' then { return true }
    if last == '&' and first == '^' then { return true }
    if last == '<' and first == '-' then { return true }
    if last == '<' and first == '<' then { return true }
    if last == '>' and first == '>' then { return true }
    if first == '=' and (last == '+' or last == '-' or last == '*' or last == '/' or last == '%' or last == '&' or last == '|' or last == '^' or last == '<' or last == '>') then {
        return true
    }
    return false
}

function stage1_fmt_need_space(mutable st: Stage1FmtState, cur_kind: Stage1TokenKind, cur_text: string, cur_generic: boolean, cur_unary: boolean) -> boolean {
    if st.at_line_start then {
        return false
    }
    when st.prev is {
        Option.none => { return false }
        Option.some(value: p) => {
            let need = stage1_fmt_base_need_space(p, cur_kind, cur_generic, cur_unary)
            let mutable need2 = need
            if st.pending_space then {
                let cur_op = stage1_fmt_kind_op_or(cur_kind, "")
                if cur_op == ")" or cur_op == "]" or cur_op == "}}" or cur_op == "," or cur_op == "." or cur_op == ":" then {
                    need2 = need
                } else {
                    need2 = true
                }
            }
            if need2 then {
                return true
            }
            if p.p_generic and p.p_text == ">" and cur_generic and stage1_fmt_kind_is_op(cur_kind, ">") then {
                return false
            }
            return stage1_fmt_would_merge(p.p_text, cur_text)
        }
    }
    return false
}

// ---- comment writing -----------------------------------------------------

function stage1_fmt_write_block_comment_text(mutable st: Stage1FmtState, cmt: Stage1LexComment) {
    let text = stage1_driver_normalize_newlines(cmt.ctext)
    let lines = stage1_fmt_split_lines(text)
    if lines.length() == 1 then {
        stage1_fmt_write_text(st, lines[0])
        return
    }
    let orig_col0 = cmt.column - 1
    let mutable orig = orig_col0
    if orig < 0 then {
        orig = 0
    }
    let mutable level = st.indent
    if not st.at_line_start then {
        level = st.cur_line_indent
    }
    let base_spaces = level * 4
    stage1_fmt_write_text(st, lines[0])
    let mutable i = 1
    while i < lines.length() {
        stage1_fmt_buf_char(st, '\n')
        let rel = stage1_fmt_ltrim_up_to(orig, lines[i])
        if rel != "" then {
            stage1_fmt_buf_repeat_space(st, base_spaces)
            stage1_fmt_buf_append(st, rel)
        }
        i += 1
    }
    st.saw = true
    let last_line = lines[lines.length() - 1]
    st.at_line_start = last_line == ""
}

// ---- main printer --------------------------------------------------------

function stage1_fmt_brace_kind_at(mutable st: Stage1FmtState, tidx: integer) -> Stage1FmtBraceKind {
    when st.ann[tidx].brace_kind is {
        Option.some(value: k) => { return k }
        Option.none => { return Stage1FmtBraceKind.fb_block }
    }
    return Stage1FmtBraceKind.fb_block
}

function stage1_fmt_is_block_brace_kind(kind: Stage1FmtBraceKind) -> boolean {
    when kind is {
        Stage1FmtBraceKind.fb_block => { return true }
        Stage1FmtBraceKind.fb_record => { return true }
        Stage1FmtBraceKind.fb_choice => { return true }
        Stage1FmtBraceKind.fb_interface => { return true }
        Stage1FmtBraceKind.fb_map => { return false }
    }
    return true
}

function stage1_fmt_frame_of_block_kind(kind: Stage1FmtBraceKind) -> Stage1FmtBlockKind {
    when kind is {
        Stage1FmtBraceKind.fb_record => { return Stage1FmtBlockKind.bk_record }
        Stage1FmtBraceKind.fb_choice => { return Stage1FmtBlockKind.bk_choice }
        Stage1FmtBraceKind.fb_interface => { return Stage1FmtBlockKind.bk_interface }
        _ => { return Stage1FmtBlockKind.bk_block }
    }
    return Stage1FmtBlockKind.bk_block
}

function stage1_fmt_post_token(
    mutable st: Stage1FmtState,
    tok: Stage1Token,
    text: string,
    tidx: integer,
    cur_generic: boolean,
    cur_type: boolean,
    cur_unary: boolean,
    prev_before: Option<Stage1FmtPrevInfo>) {    if st.ann[tidx].member_end then {
        stage1_fmt_buf_char(st, ',')
        st.at_line_start = false
        st.saw = true
        if st.frames.length() > 0 then {
            let mutable f = st.frames[st.frames.length() - 1]
            when f.fkind is {
                Stage1FmtFrameKind.fmt_fk_block(kind: bk) => {
                    when bk is {
                        Stage1FmtBlockKind.bk_record => {
                            f.pending = true
                            f.fresh = false
                        }
                        Stage1FmtBlockKind.bk_choice => {
                            f.pending = true
                            f.fresh = false
                        }
                        Stage1FmtBlockKind.bk_interface => {
                            f.pending = true
                            f.fresh = false
                        }
                        _ => { }
                    }
                }
                _ => { }
            }
        }
    }
    let mutable after_dot = false
    when prev_before is {
        Option.some(value: pv) => {
            if pv.p_text == "." then {
                after_dot = true
            }
        }
        Option.none => { }
    }
    st.prev = Option.some(value: Stage1FmtPrevInfo(
        p_kind: tok.kind, p_text: text, p_generic: cur_generic,
        p_type: cur_type, p_unary: cur_unary, p_after_dot: after_dot))
}

function stage1_fmt_handle_open_brace(
    mutable st: Stage1FmtState,
    atom_index: integer,
    tok: Stage1Token,
    text: string,
    tidx: integer,
    is_block: boolean,
    base: integer) {    if is_block then {
        let kind = stage1_fmt_brace_kind_at(st, tidx)
        let mutable empty = false
        if atom_index + 1 < st.an then {
            when st.atoms[atom_index + 1] is {
                Stage1FmtAtom.fmt_atom_tok(value: t) => {
                    if stage1_fmt_kind_is_op(t.tok.kind, "}}") then {
                        empty = true
                    }
                }
                _ => { }
            }
        }
        let mutable frame = Stage1FmtFrame(
            fkind: Stage1FmtFrameKind.fmt_fk_block(kind: stage1_fmt_frame_of_block_kind(kind)),
            base: base, multiline: true, empty: false,
            pending: true, fresh: true)
        if empty then {
            frame = Stage1FmtFrame(
                fkind: Stage1FmtFrameKind.fmt_fk_block(kind: stage1_fmt_frame_of_block_kind(kind)),
                base: base, multiline: false, empty: true,
                pending: false, fresh: false)
        }
        st.frames.push(frame)
        if not empty then {
            st.indent = base + 1
        }
    } else {
        let ml = st.multi[tidx]
        let frame = Stage1FmtFrame(
            fkind: Stage1FmtFrameKind.fmt_fk_group(gkind: '{'),
            base: base, multiline: ml, empty: false,
            pending: ml, fresh: ml)
        st.frames.push(frame)
        if ml then {
            st.indent = base + 1
        }
    }
}

function stage1_fmt_handle_open_group(mutable st: Stage1FmtState, tidx: integer, gkind: character, base: integer) {
    let ml = st.multi[tidx]
    let frame = Stage1FmtFrame(
        fkind: Stage1FmtFrameKind.fmt_fk_group(gkind: gkind),
        base: base, multiline: ml, empty: false,
        pending: ml, fresh: ml)
    st.frames.push(frame)
    if ml then {
        st.indent = base + 1
    }
}

function stage1_fmt_handle_close(
    mutable st: Stage1FmtState,
    atom: Stage1FmtAtom,
    tok: Stage1Token,
    text: string,
    tidx: integer,
    cur_generic: boolean) {    let prev_before = st.prev
    st.pending_space = false
    if st.frames.length() == 0 then {
        stage1_fmt_write_text(st, text)
        when atom is {
            Stage1FmtAtom.fmt_atom_tok(value: t) => { st.last_end_line = t.t_line1 }
            _ => { }
        }
        return
    }
    let mutable f = st.frames[st.frames.length() - 1]
    let cur_type = st.ann[tidx].type_ctx
    when f.fkind is {
        Stage1FmtFrameKind.fmt_fk_block(kind: _) => {
            if f.empty then {
                stage1_fmt_write_text(st, text)
                st.frames.pop()
            } else {
                stage1_fmt_break_line(st)
                st.indent = f.base
                stage1_fmt_write_text(st, text)
                st.frames.pop()
                st.indent = f.base
            }
        }
        Stage1FmtFrameKind.fmt_fk_group(gkind: _) => {
            if f.multiline then {
                stage1_fmt_break_line(st)
                st.indent = f.base
                stage1_fmt_write_text(st, text)
                st.frames.pop()
                st.indent = f.base
            } else {
                stage1_fmt_write_text(st, text)
                st.frames.pop()
            }
        }
    }
    when atom is {
        Stage1FmtAtom.fmt_atom_tok(value: t) => { st.last_end_line = t.t_line1 }
        _ => { }
    }
    stage1_fmt_post_token(st, tok, text, tidx, cur_generic, cur_type, false, prev_before)
}

function stage1_fmt_handle_sep(mutable st: Stage1FmtState, semi: boolean) {
    let mutable need_semi = false
    if semi then {
        when st.prev is {
            Option.some(value: p) => {
                let probe = Stage1Token(
                    kind: p.p_kind, line: 1, column: 1, offset: 0)
                if not (stage1_layout_can_end_statement(probe, p.p_after_dot)) then {
                    need_semi = true
                }
            }
            Option.none => { }
        }
    }
    if need_semi and not st.at_line_start then {
        st.pending_space = false
        stage1_fmt_buf_char(st, ';')
        st.saw = true
    } else if need_semi then {
        st.pending_space = false
        stage1_fmt_write_indent(st)
        stage1_fmt_buf_char(st, ';')
        st.saw = true
    }
    if st.frames.length() > 0 then {
        let mutable f = st.frames[st.frames.length() - 1]
        f.pending = false
        f.fresh = false
    }
    stage1_fmt_break_line(st)
    st.pending_space = false
    st.prev = Option.none
}

function stage1_fmt_consume_pending_for_new_line(mutable st: Stage1FmtState) {
    if st.frames.length() > 0 then {
        let mutable f = st.frames[st.frames.length() - 1]
        if f.pending then {
            let was_fresh = f.fresh
            f.pending = false
            f.fresh = false
            if was_fresh then {
                st.suppress_blank = true
                when f.fkind is {
                    Stage1FmtFrameKind.fmt_fk_block(kind: _) => {
                        st.prev = Option.none
                    }
                    _ => { }
                }
            }
            when f.fkind is {
                Stage1FmtFrameKind.fmt_fk_block(kind: bk) => {
                    when bk is {
                        Stage1FmtBlockKind.bk_record => { st.prev = Option.none }
                        Stage1FmtBlockKind.bk_choice => { st.prev = Option.none }
                        Stage1FmtBlockKind.bk_interface => { st.prev = Option.none }
                        _ => { }
                    }
                }
                _ => { }
            }
        }
    }
}

function stage1_fmt_handle_comment(mutable st: Stage1FmtState, c: Stage1FmtCmtAtom) {
    let cmt = c.cmt
    let mutable is_line = true
    when cmt.ckind is {
        Stage1LexCommentKind.block_comment => { is_line = false }
        _ => { is_line = true }
    }
    let trailing_output = c.c_trail and not st.at_line_start
    if trailing_output then {
        stage1_fmt_emit_space(st)
        if is_line then {
            let text = stage1_fmt_rtrim_horizontal(cmt.ctext)
            stage1_fmt_write_text(st, text)
            if st.frames.length() > 0 then {
                let mutable f = st.frames[st.frames.length() - 1]
                f.fresh = false
                f.pending = false
            }
            stage1_fmt_break_line(st)
            st.last_end_line = c.c_line1
        } else {
            stage1_fmt_write_block_comment_text(st, cmt)
            st.last_end_line = c.c_line1
            if st.frames.length() > 0 then {
                let mutable f = st.frames[st.frames.length() - 1]
                f.fresh = false
                if c.c_break_after then {
                    f.pending = false
                    stage1_fmt_break_line(st)
                }
            } else {
                if c.c_break_after then {
                    stage1_fmt_break_line(st)
                }
            }
            if not c.c_break_after then {
                st.pending_space = true
            }
        }
    } else {
        stage1_fmt_consume_pending_for_new_line(st)
        let force = not st.at_line_start
        stage1_fmt_begin_atom_line(st, force, c.c_line0)
        if is_line then {
            let text = stage1_fmt_rtrim_horizontal(cmt.ctext)
            stage1_fmt_write_text(st, text)
            if st.frames.length() > 0 then {
                let mutable f = st.frames[st.frames.length() - 1]
                f.fresh = false
            }
            stage1_fmt_break_line(st)
            st.last_end_line = c.c_line1
        } else {
            stage1_fmt_write_block_comment_text(st, cmt)
            st.last_end_line = c.c_line1
            if st.frames.length() > 0 then {
                let mutable f = st.frames[st.frames.length() - 1]
                f.fresh = false
            }
            if c.c_break_after then {
                if st.frames.length() > 0 then {
                    let mutable f = st.frames[st.frames.length() - 1]
                    f.pending = false
                }
                stage1_fmt_break_line(st)
            } else {
                st.pending_space = true
            }
        }
    }
}

function stage1_fmt_next_non_comment_tok(atoms: [Stage1FmtAtom], i: integer, n: integer) -> Option<Stage1FmtTokAtom> {
    let mutable j = i + 1
    let mutable done = false
    let mutable found: Option<Stage1FmtTokAtom> = Option.none
    while j < n and not done {
        when atoms[j] is {
            Stage1FmtAtom.fmt_atom_cmt(value: _) => {
                j += 1
            }
            Stage1FmtAtom.fmt_atom_tok(value: t) => {
                found = Option.some(value: t)
                done = true
            }
            Stage1FmtAtom.fmt_atom_sep(semi: _) => {
                done = true
            }
        }
    }
    return found
}

function stage1_fmt_is_trailing_comma_to_skip(mutable st: Stage1FmtState, atoms: [Stage1FmtAtom], i: integer) -> boolean {
    when stage1_fmt_next_non_comment_tok(atoms, i, st.an) is {
        Option.some(value: t) => {
            let op = stage1_fmt_kind_op_or(t.tok.kind, "")
            if op == ")" or op == "]" or op == "}}" then {
                if st.frames.length() > 0 then {
                    let mutable f = st.frames[st.frames.length() - 1]
                    when f.fkind is {
                        Stage1FmtFrameKind.fmt_fk_group(gkind: _) => {
                            return not f.multiline
                        }
                        _ => { }
                    }
                }
                return false
            }
            if op == ">" or op == ">>" then {
                if t.tidx >= 0 and st.ann[t.tidx].generic then {
                    return true
                }
            }
            return false
        }
        Option.none => { return false }
    }
    return false
}

function stage1_fmt_handle_tok(mutable st: Stage1FmtState, atoms: [Stage1FmtAtom], i: integer, a: Stage1FmtTokAtom) {
    let tok = a.tok
    let text = a.text
    let tidx = a.tidx
    let line0 = a.t_line0
    let line1 = a.t_line1
    let kind = tok.kind
    let cur_generic = st.ann[tidx].generic
    let cur_type = st.ann[tidx].type_ctx
    let op = stage1_fmt_kind_op_or(kind, "")
    let mutable cur_unary = false
    if op == "-" or op == "+" then {
        cur_unary = stage1_fmt_compute_unary(st.prev)
    } else if op == "~" then {
        cur_unary = true
    }
    if st.frames.length() > 0 then {
        let mutable f = st.frames[st.frames.length() - 1]
        if f.pending then {
            let was_fresh = f.fresh
            f.pending = false
            f.fresh = false
            if was_fresh then {
                st.suppress_blank = true
                when f.fkind is {
                    Stage1FmtFrameKind.fmt_fk_block(kind: _) => {
                        st.prev = Option.none
                    }
                    _ => { }
                }
            }
            when f.fkind is {
                Stage1FmtFrameKind.fmt_fk_block(kind: bk) => {
                    when bk is {
                        Stage1FmtBlockKind.bk_record => { st.prev = Option.none }
                        Stage1FmtBlockKind.bk_choice => { st.prev = Option.none }
                        Stage1FmtBlockKind.bk_interface => { st.prev = Option.none }
                        _ => { }
                    }
                }
                _ => { }
            }
            stage1_fmt_break_line(st)
        }
    }
    let mutable need = false
    if op == "{{" and stage1_fmt_is_block_brace_kind(stage1_fmt_brace_kind_at(st, tidx)) then {
        let mutable prev_some = false
        when st.prev is {
            Option.some(value: _) => { prev_some = true }
            Option.none => { }
        }
        need = (not st.at_line_start) and prev_some
    } else {
        need = stage1_fmt_need_space(st, kind, text, cur_generic, cur_unary)
    }
    st.pending_space = false
    if need then {
        stage1_fmt_emit_space(st)
    }
    let mutable base = st.cur_line_indent
    if st.at_line_start then {
        base = st.indent
    }
    stage1_fmt_begin_atom_line(st, false, line0)
    let prev_before = st.prev
    stage1_fmt_write_text(st, text)
    st.last_end_line = line1
    if op == "(" then {
        stage1_fmt_handle_open_group(st, tidx, '(', base)
    } else if op == "[" then {
        stage1_fmt_handle_open_group(st, tidx, '[', base)
    } else if op == "{{" then {
        let kind_b = stage1_fmt_brace_kind_at(st, tidx)
        stage1_fmt_handle_open_brace(st, i, tok, text, tidx, stage1_fmt_is_block_brace_kind(kind_b), base)
    }
    stage1_fmt_post_token(st, tok, text, tidx, cur_generic, cur_type, cur_unary, prev_before)
}

function stage1_fmt_format_source(source: string) -> Result<string, Stage1DriverError> {
    let src = stage1_driver_normalize_newlines(source)
    when stage1_lexer_scan_source(src) is {
        Result.error(problem: e) => {
            return Result.error(problem: stage1_driver_error_phase(
                e.message, e.line, e.column, "parse"))
        }
        Result.ok(value: scan) => {
            let tokens = stage1_layout_apply_layout(scan.tokens)
            let mutable has_asm = false
            let mutable ti = 0
            while ti < scan.tokens.length() {
                let k = scan.tokens[ti].kind
                when k is {
                    Stage1TokenKind.keyword(name: name) => {
                        if name == "asm" or name == "naked_asm" then {
                            has_asm = true
                        }
                    }
                    _ => { }
                }
                ti += 1
            }
            if not has_asm then {
                let mutable vt: [Stage1Token] = []
                let mutable vi = 0
                while vi < tokens.length() {
                    vt.push(tokens[vi])
                    vi += 1
                }
                try {
                    let parsed_program = stage1_parser_parse_program_tokens(vt)
                    let _unused = parsed_program
                } catch err: Stage1ParseError {
                    return Result.error(problem: stage1_driver_error_phase(
                        err.message, err.line, err.column, "parse"))
                }
            }
            try {
                let anns = stage1_fmt_annotate_tokens(tokens)
                let atoms = stage1_fmt_build_atoms(src, tokens, scan.spans, scan.comments)
                let multi = stage1_fmt_compute_group_multiline(tokens, atoms)
                let mutable st = Stage1FmtState(
                    buf: new_string_builder(),
                    buf_len: 0,
                    buf_last: -1,
                    buf_last2: -1,
                    indent: 0,
                    at_line_start: true,
                    saw: false,
                    last_end_line: 0,
                    cur_line_indent: 0,
                    suppress_blank: false,
                    pending_space: false,
                    prev: Option.none,
                    frames: [],
                    ann: anns,
                    multi: multi,
                    atoms: atoms,
                    an: atoms.length())
                let mutable i = 0
                while i < st.an {
                    when st.atoms[i] is {
                        Stage1FmtAtom.fmt_atom_sep(semi: semi) => {
                            let mutable in_map = false
                            if st.frames.length() > 0 then {
                                let mutable f = st.frames[st.frames.length() - 1]
                                when f.fkind is {
                                    Stage1FmtFrameKind.fmt_fk_group(gkind: g) => {
                                        if g == '{' then {
                                            in_map = true
                                        }
                                    }
                                    _ => { }
                                }
                            }
                            if not in_map then {
                                stage1_fmt_handle_sep(st, semi)
                            }
                        }
                        Stage1FmtAtom.fmt_atom_cmt(value: c) => {
                            stage1_fmt_handle_comment(st, c)
                        }
                        Stage1FmtAtom.fmt_atom_tok(value: a) => {
                            let op = stage1_fmt_kind_op_or(a.tok.kind, "")
                            if op == ")" or op == "]" or op == "}}" then {
                                stage1_fmt_handle_close(
                                    st, st.atoms[i], a.tok, a.text, a.tidx,
                                    st.ann[a.tidx].generic)
                            } else if op == "," and st.ann[a.tidx].member_sep then {
                            } else if op == "," and stage1_fmt_is_trailing_comma_to_skip(st, st.atoms, i) then {
                            } else {
                                stage1_fmt_handle_tok(st, st.atoms, i, a)
                            }
                        }
                    }
                    i += 1
                }
                let s = st.buf.to_string()
                let mutable n = s.length()
                while n > 0 and s[n - 1] == '\n' {
                    n -= 1
                }
                if n == 0 then {
                    return Result.ok(value: "")
                }
                return Result.ok(value: s[from 0 until n] + "\n")
            } catch err: Stage1FmtError {
                return Result.error(problem: stage1_driver_error_phase(
                    err.message, err.line, err.column, "parse"))
            }
        }
    }
    return Result.error(problem: stage1_driver_error("unreachable", 0, 0))
}

// ---- diff output (bin/x.ml print_fmt_diff) -------------------------------

function stage1_fmt_split_on_newline_keep(s: string) -> [string] {
    let n = s.length()
    let mutable out: [string] = []
    let mutable start = 0
    let mutable i = 0
    while i < n {
        if s[i] == '\n' then {
            out.push(s[from start until i])
            i += 1
            start = i
        } else {
            i += 1
        }
    }
    out.push(s[from start until n])
    return out
}

function stage1_fmt_split_lines_for_diff(s: string) -> [string] {
    let mutable text = s
    if text.length() > 0 and text[text.length() - 1] == '\n' then {
        text = text[from 0 until text.length() - 1]
    }
    if text.length() == 0 then {
        let empty: [string] = []
        return empty
    }
    return stage1_fmt_split_on_newline_keep(text)
}

function stage1_fmt_diff_text(path: string, old_src: string, new_src: string) -> string {
    if old_src == new_src then {
        return ""
    }
    let old = stage1_fmt_split_lines_for_diff(old_src)
    let neu = stage1_fmt_split_lines_for_diff(new_src)
    let ol = old.length()
    let nl = neu.length()
    let mutable pref = 0
    while pref < ol and pref < nl and old[pref] == neu[pref] {
        pref += 1
    }
    let mutable suf = 0
    while suf < ol - pref and suf < nl - pref and old[ol - 1 - suf] == neu[nl - 1 - suf] {
        suf += 1
    }
    let mutable out = new_string_builder()
    out.append("--- " + path + "\n")
    out.append("+++ " + path + "\n")
    let old_start = pref + 1
    let old_count = ol - pref - suf
    let new_start = pref + 1
    let new_count = nl - pref - suf
    out.append("@@ -" + string(old_start) + "," + string(old_count) + " +" + string(new_start) + "," + string(new_count) + " @@\n")
    let mutable i = pref
    while i < ol - suf {
        out.append("-" + old[i] + "\n")
        i += 1
    }
    i = pref
    while i < nl - suf {
        out.append("+" + neu[i] + "\n")
        i += 1
    }
    return out.to_string()
}

// ---- standalone xfmt CLI argument parsing (compiler/bin/xfmt.ml) --------

record Stage1DriverXfmtArgs {
    write: boolean,
    list_changed: boolean,
    diff: boolean,
    ast_check: boolean,
    help: boolean,
    files: [string],
    error: string,
}

function stage1_driver_parse_xfmt_args(args: [string]) -> Stage1DriverXfmtArgs {
    let mutable write = false
    let mutable list_changed = false
    let mutable diff = false
    let mutable ast_check = false
    let mutable help = false
    let mutable files: [string] = []
    let mutable bad_opt = ""
    let mutable stopped = false
    let mutable i = 0
    while i < args.length() and not stopped {
        let a = args[i]
        if a == "--" then {
            let mutable j = i + 1
            while j < args.length() {
                files.push(args[j])
                j += 1
            }
            stopped = true
        } else if a == "-" then {
            files.push(a)
            i += 1
        } else if a.length() > 1 and strings.starts_with(a, "-") then {
            if a == "-h" or a == "--help" then {
                help = true
            } else if a == "-w" or a == "--write" then {
                write = true
            } else if a == "-l" or a == "--list" then {
                list_changed = true
            } else if a == "--check" then {
                list_changed = true
            } else if a == "-d" or a == "--diff" then {
                diff = true
            } else if a == "--ast-check" then {
                ast_check = true
            } else if bad_opt == "" then {
                bad_opt = a
            }
            i += 1
        } else {
            files.push(a)
            i += 1
        }
    }
    let mutable error = ""
    if bad_opt != "" then {
        error = "unknown option `" + bad_opt + "`"
    }
    return Stage1DriverXfmtArgs(
        write: write, list_changed: list_changed, diff: diff,
        ast_check: ast_check, help: help, files: files, error: error)
}
