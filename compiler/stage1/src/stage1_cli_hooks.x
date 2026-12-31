// X stage1 self-hosting compiler: CLI integration hooks for the Round 4
// backends (module stage1_cli_hooks)
//
// This module is the single contract surface between `stage1_main.x` and the
// backends merged in Round 4:
//
//   * FTLC pipeline / facts / cache (王贲): stage1_driver_pipeline_resolve,
//       stage1_driver_pipeline_apply, stage1_driver_facts_json,
//       stage1_driver_cache_compile (and stage1_driver_diff_opt_run is called
//       directly by stage1_main)
//   * LLVM / native / JIT (蒙武): stage1_backend_api compile_xir_to_llvm /
//       compile_xir_to_native / jit_run_xir, called with the shared backend
//       options `is_release` and `gc_kind` (default GC = lxr)
//   * pure-X interpreter + GC selection hook (王翦): stage1_cli_hooks_interp_run
//       / stage1_cli_hooks_interp_run_gc execute XIR through
//       stage1_interp.interp_exec_program with one of the four pure-X
//       collectors (default lxr, switchable via --gc / X_GC).
//
// Defaults (mirrored by compiler/lib/xcli_hooks.ml):
//   * backend: Native x86-64 for debug builds, LLVM IR for release builds
//     (`--backend native|llvm|c|jit|interp`, `--native`, `--legacy-c`,
//     `--jit`, `--interp`, `--emit-llvm` override);
//   * GC: lxr (`--gc=lxr|zgc|greentea|datas`, default lxr).

module stage1_cli_hooks

import filesystem
import os
import strings
import stage1_backend_api
import stage1_driver
import stage1_interp
import stage1_xir

// ---------------------------------------------------------------- types

choice Stage1CliBackend {
    cb_c,
    cb_native,
    cb_llvm,
    cb_jit,
    cb_interp,
}

choice Stage1CliGc {
    gc_lxr,
    gc_zgc,
    gc_greentea,
    gc_datas,
}

record Stage1CliHooksOpts {
    backend: Stage1CliBackend,
    backend_explicit: boolean,
    gc: Stage1CliGc,
    gc_name: string,
    pipeline: string,
    facts: string,
    has_facts: boolean,
    cache: boolean,
    has_cache: boolean,
    emit_llvm: string,
    has_emit_llvm: boolean,
    jit: boolean,
    interp: boolean,
    native: boolean,
    legacy_c: boolean,
    remaining: [string],
    error: string,
    help: boolean,
}

// ---------------------------------------------------------------- names

function stage1_cli_hooks_default_gc() -> Stage1CliGc {
    return Stage1CliGc.gc_lxr
}

function stage1_cli_hooks_default_gc_name() -> string {
    return "lxr"
}

function stage1_cli_hooks_gc_name(gc: Stage1CliGc) -> string {
    when gc is {
        Stage1CliGc.gc_lxr => { return "lxr" }
        Stage1CliGc.gc_zgc => { return "zgc" }
        Stage1CliGc.gc_greentea => { return "greentea" }
        Stage1CliGc.gc_datas => { return "datas" }
    }
    return "lxr"
}

function stage1_cli_hooks_gc_names() -> [string] {
    return ["lxr", "zgc", "greentea", "datas"]
}

function stage1_cli_hooks_parse_gc(raw: string) -> Option<Stage1CliGc> {
    let lower = strings.to_ascii_lower(strings.trim(raw))
    if lower == "lxr" then {
        return Option.some(value: Stage1CliGc.gc_lxr)
    }
    if lower == "zgc" then {
        return Option.some(value: Stage1CliGc.gc_zgc)
    }
    if lower == "greentea" or lower == "green-tea" or lower == "green_tea" then {
        return Option.some(value: Stage1CliGc.gc_greentea)
    }
    if lower == "datas" then {
        return Option.some(value: Stage1CliGc.gc_datas)
    }
    return Option.none
}

function stage1_cli_hooks_backend_name(b: Stage1CliBackend) -> string {
    when b is {
        Stage1CliBackend.cb_c => { return "c" }
        Stage1CliBackend.cb_native => { return "native" }
        Stage1CliBackend.cb_llvm => { return "llvm" }
        Stage1CliBackend.cb_jit => { return "jit" }
        Stage1CliBackend.cb_interp => { return "interp" }
    }
    return "c"
}

function stage1_cli_hooks_parse_backend(raw: string) -> Option<Stage1CliBackend> {
    let lower = strings.to_ascii_lower(strings.trim(raw))
    if lower == "native" or lower == "x86-64" or lower == "x86_64" then {
        return Option.some(value: Stage1CliBackend.cb_native)
    }
    if lower == "llvm" or lower == "llvm-ir" or lower == "llvm_ir" then {
        return Option.some(value: Stage1CliBackend.cb_llvm)
    }
    if lower == "c" or lower == "legacy-c" or lower == "legacy_c" then {
        return Option.some(value: Stage1CliBackend.cb_c)
    }
    if lower == "jit" then {
        return Option.some(value: Stage1CliBackend.cb_jit)
    }
    if lower == "interp" or lower == "interpreter" then {
        return Option.some(value: Stage1CliBackend.cb_interp)
    }
    return Option.none
}

// Phase 2B switch point: flip to true (together with
// xcli_hooks.phase2b_native_llvm_default in compiler/lib/xcli_hooks.ml) once
// legion/backend-r4 and legion/wangjian are merged, making Native x86-64 the
// debug default and LLVM the release default.  Until then the legacy C backend
// stays the default so existing tests and the C-based bootstrap fixed point
// remain stable.
function stage1_cli_hooks_phase2b_native_llvm_default() -> boolean {
    return true
}

function stage1_cli_hooks_default_backend_for(release: boolean) -> Stage1CliBackend {
    if stage1_cli_hooks_phase2b_native_llvm_default() then {
        if release then {
            return Stage1CliBackend.cb_llvm
        }
        return Stage1CliBackend.cb_native
    }
    return Stage1CliBackend.cb_c
}

function stage1_cli_hooks_default_backend() -> Stage1CliBackend {
    return stage1_cli_hooks_default_backend_for(false)
}

// Effective backend for build/run after parsing --release/--debug: an
// explicit backend option always wins; otherwise Native(debug) / LLVM(release)
// when the Phase 2B switch is enabled (legacy C if disabled).
function stage1_cli_hooks_resolve_backend_name(hooks: Stage1CliHooksOpts, is_release: boolean) -> string {
    if hooks.backend_explicit then {
        return stage1_cli_hooks_backend_name(hooks.backend)
    }
    return stage1_cli_hooks_backend_name(stage1_cli_hooks_default_backend_for(is_release))
}

// ---------------------------------------------------------------- option parsing

function stage1_cli_hooks_parse_args(args: [string]) -> Stage1CliHooksOpts {
    let mutable backend = Stage1CliBackend.cb_c
    let mutable backend_explicit = false
    let mutable gc = Stage1CliGc.gc_lxr
    let mutable gc_explicit = false
    let mutable pipeline = "legacy"
    let mutable facts = ""
    let mutable has_facts = false
    let mutable cache = false
    let mutable has_cache = false
    let mutable emit_llvm = ""
    let mutable has_emit_llvm = false
    let mutable jit = false
    let mutable interp = false
    let mutable native = false
    let mutable legacy_c = false
    let mutable remaining: [string] = []
    let mutable error = ""
    let mutable help = false
    let mutable i = 0
    while i < args.length() and error == "" and not help {
        let a = args[i]
        if a == "--" then {
            // pass-through separator: keep everything from here verbatim
            let mutable k = i
            while k < args.length() {
                remaining.push(args[k])
                k += 1
            }
            i = args.length()
        } else if a == "-h" or a == "--help" then {
            help = true
            let mutable k = i
            while k < args.length() {
                remaining.push(args[k])
                k += 1
            }
            i = args.length()
        } else if a == "--native" then {
            native = true
            legacy_c = false
            backend = Stage1CliBackend.cb_native
            backend_explicit = true
            i += 1
        } else if a == "--legacy-c" then {
            legacy_c = true
            native = false
            backend = Stage1CliBackend.cb_c
            backend_explicit = true
            i += 1
        } else if a == "--jit" then {
            jit = true
            backend = Stage1CliBackend.cb_jit
            backend_explicit = true
            i += 1
        } else if a == "--interp" then {
            interp = true
            backend = Stage1CliBackend.cb_interp
            backend_explicit = true
            i += 1
        } else if a == "--backend" then {
            if i + 1 >= args.length() then {
                error = "option `--backend` requires a value"
            } else {
                when stage1_cli_hooks_parse_backend(args[i + 1]) is {
                    Option.some(value: b) => {
                        backend = b
                        backend_explicit = true
                        let bname = stage1_cli_hooks_backend_name(b)
                        native = bname == "native"
                        legacy_c = bname == "c"
                        jit = bname == "jit"
                        interp = bname == "interp"
                        i += 2
                    }
                    Option.none => {
                        error = "invalid --backend value `" + args[i + 1] + "` (expected native, llvm, c, jit, or interp)"
                    }
                }
            }
        } else if strings.starts_with(a, "--backend=") then {
            let v = a[from 10 until a.length()]
            when stage1_cli_hooks_parse_backend(v) is {
                Option.some(value: b) => {
                    backend = b
                    backend_explicit = true
                    let bname = stage1_cli_hooks_backend_name(b)
                    native = bname == "native"
                    legacy_c = bname == "c"
                    jit = bname == "jit"
                    interp = bname == "interp"
                    i += 1
                }
                Option.none => {
                    error = "invalid --backend value `" + v + "` (expected native, llvm, c, jit, or interp)"
                }
            }
        } else if a == "--emit-llvm" then {
            if i + 1 >= args.length() then {
                error = "option `--emit-llvm` requires a value"
            } else {
                emit_llvm = args[i + 1]
                has_emit_llvm = true
                backend = Stage1CliBackend.cb_llvm
                i += 2
            }
        } else if strings.starts_with(a, "--emit-llvm=") then {
            emit_llvm = a[from 12 until a.length()]
            has_emit_llvm = true
            backend = Stage1CliBackend.cb_llvm
            i += 1
        } else if a == "--gc" then {
            if i + 1 >= args.length() then {
                error = "option `--gc` requires a value"
            } else {
                when stage1_cli_hooks_parse_gc(args[i + 1]) is {
                    Option.some(value: g) => {
                        gc = g
                        gc_explicit = true
                        i += 2
                    }
                    Option.none => {
                        error = "invalid --gc value `" + args[i + 1] + "` (expected lxr, zgc, greentea, or datas)"
                    }
                }
            }
        } else if strings.starts_with(a, "--gc=") then {
            let v = a[from 5 until a.length()]
            when stage1_cli_hooks_parse_gc(v) is {
                Option.some(value: g) => {
                    gc = g
                    gc_explicit = true
                    i += 1
                }
                Option.none => {
                    error = "invalid --gc value `" + v + "` (expected lxr, zgc, greentea, or datas)"
                }
            }
        } else if a == "--pipeline" then {
            if i + 1 >= args.length() then {
                error = "option `--pipeline` requires a value"
            } else {
                pipeline = args[i + 1]
                i += 2
            }
        } else if strings.starts_with(a, "--pipeline=") then {
            pipeline = a[from 11 until a.length()]
            i += 1
        } else if a == "--facts" then {
            if i + 1 >= args.length() then {
                error = "option `--facts` requires a value"
            } else {
                facts = args[i + 1]
                has_facts = true
                i += 2
            }
        } else if strings.starts_with(a, "--facts=") then {
            facts = a[from 8 until a.length()]
            has_facts = true
            i += 1
        } else if a == "--cache" then {
            cache = true
            has_cache = true
            i += 1
        } else if a == "--no-cache" then {
            cache = false
            has_cache = true
            i += 1
        } else {
            remaining.push(a)
            i += 1
        }
    }
    // X_GC selects the GC when no explicit --gc flag was given.  The default
    // stays lxr; invalid values are rejected with the same diagnostic as
    // --gc so misconfiguration never silently runs a different collector.
    if error == "" and not help and not gc_explicit then {
        when os.environment("X_GC") is {
            Option.some(value: raw) => {
                let trimmed = strings.trim(raw)
                if trimmed != "" then {
                    when stage1_cli_hooks_parse_gc(trimmed) is {
                        Option.some(value: g) => { gc = g }
                        Option.none => {
                            error = "invalid X_GC value `" + raw + "` (expected lxr, zgc, greentea, or datas)"
                        }
                    }
                }
            }
            Option.none => { }
        }
    }
    return Stage1CliHooksOpts(
        backend: backend,
        backend_explicit: backend_explicit,
        gc: gc,
        gc_name: stage1_cli_hooks_gc_name(gc),
        pipeline: pipeline,
        facts: facts,
        has_facts: has_facts,
        cache: cache,
        has_cache: has_cache,
        emit_llvm: emit_llvm,
        has_emit_llvm: has_emit_llvm,
        jit: jit,
        interp: interp,
        native: native,
        legacy_c: legacy_c,
        remaining: remaining,
        error: error,
        help: help)
}

// ---------------------------------------------------------------- pipeline hooks (王贲)

// Known pass names for error messages (canonical XIR optimizer passes plus
// the stage0-compatible aliases mapped by stage1_driver_pipeline_resolve).
constant STAGE1_CLI_HOOKS_PIPELINE_PASSES: [string] = ["nop_elim", "unreachable_elim", "fallthrough_jump", "const_fold", "local_const_fold", "simplify_branches", "dce", "dead_pure", "copy_prop", "cse", "licm"]

function stage1_cli_hooks_pipeline_known(spec: string) -> boolean {
    when stage1_driver.pipeline_resolve(spec) is {
        Result.ok(value: _) => { return true }
        Result.error(problem: _) => { return false }
    }
    return false
}

function stage1_cli_hooks_pipeline_validate(spec: string) -> string {
    when stage1_driver.pipeline_resolve(spec) is {
        Result.ok(value: _) => { return "" }
        Result.error(problem: message) => { return message }
    }
    return ""
}

// FTLC pipeline hook on already-lowered XIR.  Delegates to
// stage1_driver_pipeline_resolve + stage1_driver_pipeline_apply with the
// default (empty) profile so the canonical spec drives optimization.
function stage1_cli_hooks_pipeline_apply(xir: Stage1XirProgram, spec: string) -> Result<Stage1XirProgram, string> {
    when stage1_driver.pipeline_resolve(spec) is {
        Result.ok(value: canonical) => {
            when stage1_driver.pipeline_apply(xir, canonical, "") is {
                Result.ok(value: res) => {
                    return Result.ok(value: res.xir)
                }
                Result.error(problem: e) => {
                    return Result.error(problem: e.message)
                }
            }
        }
        Result.error(problem: message) => {
            return Result.error(problem: message)
        }
    }
    return Result.error(problem: "unreachable")
}

// Full FTLC pipeline from source (frontend + middle end), used by
// stage1_main for build/run and xir/emit-c so HIR pipelines work through the
// AST frontend.
function stage1_cli_hooks_pipeline_lower(
    source: string,
    extra_dirs: [string],
    spec: string,
    profile: string) -> Result<Stage1XirProgram, Stage1DriverError> {
    when stage1_driver.pipeline_compile(source, extra_dirs, spec, profile) is {
        Result.ok(value: res) => { return Result.ok(value: res.xir) }
        Result.error(problem: e) => { return Result.error(problem: e) }
    }
    return Result.error(problem: stage1_driver_error("unreachable", 0, 0))
}

// Facts hook: per-function pipeline facts JSON (`x-stage0-facts-v1`).
function stage1_cli_hooks_facts_json(
    source: string,
    source_label: string,
    extra_dirs: [string],
    pipeline: string,
    profile: string) -> Result<string, Stage1DriverError> {
    return stage1_driver.facts_json(source, source_label, extra_dirs, pipeline, profile)
}

function stage1_cli_hooks_facts_write(
    source: string,
    source_label: string,
    extra_dirs: [string],
    path_text: string,
    pipeline: string,
    profile: string) -> Result<unit, string> {
    when stage1_driver.facts_json(source, source_label, extra_dirs, pipeline, profile) is {
        Result.ok(value: doc) => {
            when filesystem.write_text(path_text, doc) is {
                Result.ok(value: _) => {
                    return Result.ok(value: ())
                }
                Result.error(problem: e) => {
                    return Result.error(problem: path_text + ": " + e.message)
                }
            }
        }
        Result.error(problem: e) => {
            return Result.error(problem: e.message)
        }
    }
    return Result.error(problem: "unreachable")
}

// Content-addressed build cache hook (wraps stage1_driver_cache_compile).
function stage1_cli_hooks_cache_compile(
    source: string,
    extra_dirs: [string],
    pipeline: string,
    profile: string,
    cache_root: string,
    cache_kind: string,
    use_cache: boolean) -> Result<Stage1DriverCacheCompileResult, Stage1DriverError> {
    return stage1_driver.cache_compile(source, extra_dirs, pipeline, profile, cache_root, cache_kind, use_cache)
}

// diff-opt hook (wraps stage1_driver_diff_opt_run): compares debug (-O0) and
// release (-O3) execution results.
function stage1_cli_hooks_diff_opt_run(args: [string]) -> Stage1DriverDiffOptOutput {
    return stage1_driver.diff_opt_run(args)
}

// ---------------------------------------------------------------- LLVM / native / JIT hooks (蒙武)

function stage1_cli_hooks_unavailable(backend: string) -> string {
    return backend + " backend is not wired in stage1 yet (use the default C backend, --legacy-c, --native, --emit-llvm, --jit or --interp)"
}

// LLVM IR emission hook (--emit-llvm <file>), Threaded with is_release and
// gc_kind through stage1_backend_api.
function stage1_cli_hooks_emit_llvm_mode(
    xir: Stage1XirProgram,
    is_release: boolean,
    gc_kind: string) -> Result<string, string> {
    return stage1_backend_api.compile_xir_to_llvm(xir, is_release, gc_kind)
}

function stage1_cli_hooks_emit_llvm(xir: Stage1XirProgram) -> Result<string, string> {
    return stage1_cli_hooks_emit_llvm_mode(xir, false, stage1_cli_hooks_default_gc_name())
}

// Native backend hook (--native): emits a complete host executable image
// (PE32+ on Windows, ELF on Linux) via stage1_backend_api.
function stage1_cli_hooks_native_image(
    xir: Stage1XirProgram,
    is_release: boolean,
    gc_kind: string) -> Result<Bytes, string> {
    return stage1_backend_api.compile_xir_to_native(xir, is_release, gc_kind)
}

function stage1_cli_hooks_native_build_mode(
    xir: Stage1XirProgram,
    out_path: string,
    is_release: boolean,
    gc_kind: string) -> Result<unit, string> {
    when stage1_cli_hooks_native_image(xir, is_release, gc_kind) is {
        Result.ok(value: image) => {
            if out_path == "" then {
                return Result.ok(value: ())
            }
            when filesystem.write_bytes(out_path, image) is {
                Result.ok(value: _) => {
                    return Result.ok(value: ())
                }
                Result.error(problem: e) => {
                    return Result.error(problem: out_path + ": " + e.message)
                }
            }
        }
        Result.error(problem: message) => {
            return Result.error(problem: message)
        }
    }
    return Result.error(problem: "unreachable")
}

function stage1_cli_hooks_native_build(xir: Stage1XirProgram, out_path: string) -> Result<unit, string> {
    return stage1_cli_hooks_native_build_mode(xir, out_path, false, stage1_cli_hooks_default_gc_name())
}

// JIT hook (--jit): runs the scalar XIR subset through stage1_jit.
function stage1_cli_hooks_jit_run_mode(
    xir: Stage1XirProgram,
    args: [string],
    is_release: boolean,
    gc_kind: string) -> Result<integer, string> {
    return stage1_backend_api.jit_run_xir(xir, is_release, gc_kind)
}

function stage1_cli_hooks_jit_run(xir: Stage1XirProgram, args: [string]) -> Result<integer, string> {
    return stage1_cli_hooks_jit_run_mode(xir, args, false, stage1_cli_hooks_default_gc_name())
}

// ---------------------------------------------------------------- interpreter / GC hooks (王翦, phase 2)

// Pure-X interpreter hook (--interp / `x interp`): runs the XIR program with
// the pure-X interpreter and the collector named by `gc_kind` ("lxr", "zgc",
// "greentea", "datas", or "" / "default" for LXR).
function stage1_cli_hooks_interp_run_gc(xir: Stage1XirProgram, gc_kind: string, args: [string]) -> Result<integer, string> {
    return stage1_interp.interp_exec_program(xir, gc_kind, args)
}

function stage1_cli_hooks_interp_run(xir: Stage1XirProgram, args: [string]) -> Result<integer, string> {
    return stage1_cli_hooks_interp_run_gc(xir, stage1_cli_hooks_default_gc_name(), args)
}

// GC selection hook (--gc=lxr|zgc|greentea|datas, default lxr).  Validates
// the name against the pure-X GC selection layer (stage1_xrt_gc default is
// now lxr) and returns the canonical name; the actual collector selection
// stays reserved for phase 2 with the pure-X runtime GCs.
function stage1_cli_hooks_gc_select(name: string) -> Result<string, string> {
    when stage1_cli_hooks_parse_gc(name) is {
        Option.some(value: g) => {
            return Result.ok(value: stage1_cli_hooks_gc_name(g))
        }
        Option.none => {
            return Result.error(problem: "invalid --gc value `" + name + "` (expected lxr, zgc, greentea, or datas)")
        }
    }
    return Result.error(problem: "unreachable")
}
