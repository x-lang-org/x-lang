// X stage1 self-hosting compiler: CLI integration hooks for the Round 4
// backends (module stage1_cli_hooks)
//
// This module is the single contract surface between `stage1_main.x` and the
// backends that are merged in Round 4:
//
//   * FTLC pipeline (王贲):  stage1_cli_hooks_pipeline_apply / _facts_write
//   * LLVM / native / JIT (蒙武): stage1_cli_hooks_emit_llvm /
//       stage1_cli_hooks_native_build / stage1_cli_hooks_jit_run
//   * pure-X interpreter + 4 GCs (王翦): stage1_cli_hooks_interp_run /
//       stage1_cli_hooks_gc_select
//
// In Round 3 every hook is a self-contained default so `stage1_main.x`
// compiles and runs without importing the heavy backend modules.  Round 4
// only replaces the bodies of these functions with calls into
// `stage1_pipeline`, `stage1_emit_llvm`, `stage1_native*`, `stage1_xrt_gc*`
// and the interpreter; the signatures and the CLI option parsing stay
// unchanged.
//
// Defaults (mirrored by compiler/lib/xcli_hooks.ml):
//   * backend: C23 (legacy oracle) — `--native`, `--emit-llvm`, `--jit`,
//     `--interp` are explicit opt-ins;
//   * GC: lxr (`--gc=lxr|zgc|greentea|datas`, default lxr).

module stage1_cli_hooks

import bytes
import filesystem
import os
import path
import strings
import stage1_xir
import stage1_toolchain_util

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

function stage1_cli_hooks_default_backend() -> Stage1CliBackend {
    return Stage1CliBackend.cb_c
}

// ---------------------------------------------------------------- option parsing

function stage1_cli_hooks_parse_args(args: [string]) -> Stage1CliHooksOpts {
    let mutable backend = Stage1CliBackend.cb_c
    let mutable gc = Stage1CliGc.gc_lxr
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
            backend = Stage1CliBackend.cb_native
            i += 1
        } else if a == "--legacy-c" then {
            legacy_c = true
            backend = Stage1CliBackend.cb_c
            i += 1
        } else if a == "--jit" then {
            jit = true
            backend = Stage1CliBackend.cb_jit
            i += 1
        } else if a == "--interp" then {
            interp = true
            backend = Stage1CliBackend.cb_interp
            i += 1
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
    return Stage1CliHooksOpts(
        backend: backend,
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

constant STAGE1_CLI_HOOKS_PIPELINE_PASSES: [string] = ["nop_elim", "unreachable_elim", "fallthrough_jump", "local_const_fold", "simplify_branches", "dead_pure"]

function stage1_cli_hooks_pipeline_known(spec: string) -> boolean {
    let lower = strings.to_ascii_lower(strings.trim(spec))
    if lower == "" or lower == "none" or lower == "legacy" or lower == "off" then {
        return true
    }
    if lower == "default" or lower == "gated" or lower == "xir-opt" or lower == "xir" or lower == "release" or lower == "all" then {
        return true
    }
    let parts = strings.split(lower, ",")
    let mutable i = 0
    while i < parts.length() {
        let p = strings.trim(parts[i])
        if p != "" and not stage1_toolchain_util_list_contains(STAGE1_CLI_HOOKS_PIPELINE_PASSES, p) then {
            return false
        }
        i += 1
    }
    return true
}

function stage1_cli_hooks_pipeline_validate(spec: string) -> string {
    if stage1_cli_hooks_pipeline_known(spec) then {
        return ""
    }
    return "unknown pipeline pass `" + spec + "` (known: " + strings.join(STAGE1_CLI_HOOKS_PIPELINE_PASSES, ", ") + ")"
}

// FTLC pipeline hook.  Round 3 default: validate the spec and pass the XIR
// through unchanged (legacy/none semantics).  Round 4 replaces the body with
// `stage1_pipeline` (HIR/MIR/SSA/LIR) passes.
function stage1_cli_hooks_pipeline_apply(xir: Stage1XirProgram, spec: string) -> Result<Stage1XirProgram, string> {
    let err = stage1_cli_hooks_pipeline_validate(spec)
    if err != "" then {
        return Result.error(problem: err)
    }
    return Result.ok(value: xir)
}

// Facts hook: writes a minimal per-function facts JSON document.  Round 4
// replaces the body with the full stage1_pipeline facts report.
function stage1_cli_hooks_facts_write(xir: Stage1XirProgram, path_text: string, source: string, pipeline: string) -> Result<unit, string> {
    let mutable funcs: [string] = []
    let mutable i = 0
    while i < xir.functions.length() {
        let f = xir.functions[i]
        funcs.push(stage1_toolchain_util_json_object([("name", stage1_toolchain_util_json_string(f.xname)), ("params", stage1_toolchain_util_json_int(f.xparams.length())), ("slots", stage1_toolchain_util_json_int(f.xnslots)), ("instructions", stage1_toolchain_util_json_int(f.xbody.length()))]))
        i += 1
    }
    let doc = stage1_toolchain_util_json_object([("schema", stage1_toolchain_util_json_string("x-stage1-facts-v1")), ("source", stage1_toolchain_util_json_string(source)), ("pipeline", stage1_toolchain_util_json_string(pipeline)), ("functions", stage1_toolchain_util_json_array(funcs))])
    when stage1_toolchain_util_write_text(path_text, doc) is {
        Result.ok(value: _) => {
            return Result.ok(value: ())
        }
        Result.error(problem: message) => {
            return Result.error(problem: message)
        }
    }
    return Result.error(problem: "unreachable")
}

// ---------------------------------------------------------------- LLVM / native / JIT hooks (蒙武)

function stage1_cli_hooks_unavailable(backend: string) -> string {
    return backend + " backend is not wired in stage1 yet (Round 4 merges the stage1 " + backend + " backend; use the default C23 backend or --legacy-c)"
}

// LLVM IR emission hook (--emit-llvm <file>).  Round 4 body:
//   when stage1_emit_llvm.emit_program(xir) is { ... }
function stage1_cli_hooks_emit_llvm(xir: Stage1XirProgram) -> Result<string, string> {
    return Result.error(problem: stage1_cli_hooks_unavailable("LLVM"))
}

// Native backend hook (--native).  Round 4 body: stage1_native +
// stage1_native_link / stage1_native_link_elf.
function stage1_cli_hooks_native_build(xir: Stage1XirProgram, out_path: string) -> Result<unit, string> {
    return Result.error(problem: stage1_cli_hooks_unavailable("native"))
}

// JIT hook (--jit).  Round 4 body: stage1_native JIT entry.
function stage1_cli_hooks_jit_run(xir: Stage1XirProgram, args: [string]) -> Result<integer, string> {
    return Result.error(problem: stage1_cli_hooks_unavailable("JIT"))
}

// ---------------------------------------------------------------- interpreter / GC hooks (王翦)

// Pure-X interpreter hook (--interp).  Round 4 body: the pure-X XIR
// interpreter.
function stage1_cli_hooks_interp_run(xir: Stage1XirProgram, args: [string]) -> Result<integer, string> {
    return Result.error(problem: stage1_cli_hooks_unavailable("interpreter"))
}

// GC selection hook (--gc=lxr|zgc|greentea|datas, default lxr).  Round 4
// body: stage1_xrt_gc.selection_set_default_name / stage1_xrt_gc_facade.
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
