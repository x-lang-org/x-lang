// X stage1 self-hosting compiler: unified backend facade (module stage1_backend_api)
//
// Stable pure-X entry points for Round 4 driver/CLI integration.  Every
// function accepts the shared backend options `is_release` and `gc_kind` so
// callers can dispatch uniformly:
//
//   stage1_backend_api_compile_xir_to_c(xir, is_release, gc_kind)
//       -> Result<string, string>
//   stage1_backend_api_compile_xir_to_llvm(xir, is_release, gc_kind)
//       -> Result<string, string>
//   stage1_backend_api_compile_xir_to_native(xir, is_release, gc_kind)
//       -> Result<Bytes, string>          (host target: PE on Windows, ELF on Linux)
//   stage1_backend_api_compile_xir_to_native_pe(xir, is_release, gc_kind)
//       -> Result<Stage1NativeLinkOutput, string>
//   stage1_backend_api_compile_xir_to_native_elf(xir, is_release, gc_kind)
//       -> Result<Stage1NativeElfLinkOutput, string>
//   stage1_backend_api_jit_run_xir(xir, is_release, gc_kind)
//       -> Result<integer, string>
//
// Unprefixed aliases (`compile_xir_to_native`, `compile_xir_to_llvm`,
// `compile_xir_to_c`, `jit_run_xir`) are also exported for callers that use
// direct module imports.

module stage1_backend_api

import bytes
import os
import stage1_codegen
import stage1_emit_llvm
import stage1_jit
import stage1_native
import stage1_native_link
import stage1_native_link_elf
import stage1_xir
import strings

function stage1_backend_api_normalize_gc(gc_kind: string) -> string {
    let k = strings.trim(gc_kind)
    if k == "" or k == "default" or k == "lxr" then { return "lxr" }
    if k == "zgc" then { return "zgc" }
    if k == "greentea" then { return "greentea" }
    if k == "datas" then { return "datas" }
    return "lxr"
}

function stage1_backend_api_gc_mode(gc_kind: string) -> integer {
    let g = stage1_backend_api_normalize_gc(gc_kind)
    if g == "zgc" then { return 1 }
    if g == "greentea" then { return 2 }
    if g == "datas" then { return 3 }
    return 0
}

function stage1_backend_api_with_gc_marker(xir: Stage1XirProgram, gc_kind: string) -> Stage1XirProgram {
    let g = stage1_backend_api_normalize_gc(gc_kind)
    let marker = "__x_gc_default_mode_" + string(stage1_backend_api_gc_mode(gc_kind))
    let mutable globals: [string] = []
    let mutable kinds: [Stage1XirScalarKind] = []
    let mutable i = 0
    while i < xir.globals.length() {
        globals.push(xir.globals[i])
        kinds.push(xir.global_kinds[i])
        i += 1
    }
    let mutable present = false
    let mutable j = 0
    while j < globals.length() {
        if globals[j] == marker then { present = true }
        if strings.starts_with(globals[j], "__x_gc_default_mode_") then {
            globals[j] = marker
            present = true
        }
        j += 1
    }
    if not present then {
        globals.push(marker)
        kinds.push(Stage1XirScalarKind.sk_int)
    }
    return Stage1XirProgram(
        functions: xir.functions,
        globals: globals,
        global_kinds: kinds,
        init_slots: xir.init_slots,
        init_body: xir.init_body,
        records: xir.records,
        choices: xir.choices,
        global_asm: xir.global_asm,
        main_name: xir.main_name)
}

function stage1_backend_api_compile_xir_to_c(
    xir: Stage1XirProgram,
    is_release: boolean,
    gc_kind: string) -> Result<string, string> {
    try {
        return Result.ok(value: stage1_codegen_emit_program(xir))
    } catch err: Stage1CodegenError {
        return Result.error(problem: err.message)
    }
    return Result.error(problem: "unreachable")
}

function stage1_backend_api_compile_xir_to_llvm(
    xir: Stage1XirProgram,
    is_release: boolean,
    gc_kind: string) -> Result<string, string> {
    let g = stage1_backend_api_normalize_gc(gc_kind)
    when stage1_emit_llvm.stage1_emit_llvm_program_with_gc(xir, is_release, g) is {
        Result.ok(value: text) => {
            return Result.ok(value: text)
        }
        Result.error(problem: e) => {
            return Result.error(problem: stage1_emit_llvm_error_tag(e.kind) + ": " + e.message)
        }
    }
    return Result.error(problem: "unreachable")
}

function stage1_native_link_pe_with_gc(
    xir: Stage1XirProgram,
    is_release: boolean,
    gc_kind: string) -> Result<Stage1NativeLinkOutput, Stage1NativeLinkError> {
    let marked = stage1_backend_api_with_gc_marker(xir, gc_kind)
    return stage1_native_link.stage1_native_link_pe_mode(marked, is_release)
}

function stage1_native_link_elf_with_gc(
    xir: Stage1XirProgram,
    is_release: boolean,
    gc_kind: string) -> Result<Stage1NativeElfLinkOutput, Stage1NativeElfLinkError> {
    let marked = stage1_backend_api_with_gc_marker(xir, gc_kind)
    return stage1_native_link_elf.stage1_native_link_elf_link_mode(marked, is_release)
}

function stage1_backend_api_compile_xir_to_native_pe(
    xir: Stage1XirProgram,
    is_release: boolean,
    gc_kind: string) -> Result<Stage1NativeLinkOutput, string> {
    let g = stage1_backend_api_normalize_gc(gc_kind)
    when stage1_native_link_pe_with_gc(xir, is_release, g) is {
        Result.ok(value: out) => {
            return Result.ok(value: out)
        }
        Result.error(problem: e) => {
            return Result.error(problem: stage1_native_link_error_text(e))
        }
    }
    return Result.error(problem: "unreachable")
}

function stage1_backend_api_compile_xir_to_native_elf(
    xir: Stage1XirProgram,
    is_release: boolean,
    gc_kind: string) -> Result<Stage1NativeElfLinkOutput, string> {
    let g = stage1_backend_api_normalize_gc(gc_kind)
    when stage1_native_link_elf_with_gc(xir, is_release, g) is {
        Result.ok(value: out) => {
            return Result.ok(value: out)
        }
        Result.error(problem: e) => {
            return Result.error(problem: stage1_native_link_elf_error_text(e))
        }
    }
    return Result.error(problem: "unreachable")
}

function stage1_backend_api_compile_xir_to_native(
    xir: Stage1XirProgram,
    is_release: boolean,
    gc_kind: string) -> Result<Bytes, string> {
    if os.is_windows() then {
        when stage1_backend_api_compile_xir_to_native_pe(xir, is_release, gc_kind) is {
            Result.ok(value: out) => { return Result.ok(value: out.nlo_image) }
            Result.error(problem: e) => { return Result.error(problem: e) }
        }
    } else {
        when stage1_backend_api_compile_xir_to_native_elf(xir, is_release, gc_kind) is {
            Result.ok(value: out) => { return Result.ok(value: out.nlo_image) }
            Result.error(problem: e) => { return Result.error(problem: e) }
        }
    }
    return Result.error(problem: "unreachable")
}

function stage1_backend_api_jit_run_xir(
    xir: Stage1XirProgram,
    is_release: boolean,
    gc_kind: string) -> Result<integer, string> {
    return stage1_jit_run(xir, is_release)
}

// Unprefixed aliases (exact names requested by the Round 3 backend contract).
function compile_xir_to_c(
    xir: Stage1XirProgram,
    is_release: boolean,
    gc_kind: string) -> Result<string, string> {
    return stage1_backend_api_compile_xir_to_c(xir, is_release, gc_kind)
}

function compile_xir_to_llvm(
    xir: Stage1XirProgram,
    is_release: boolean,
    gc_kind: string) -> Result<string, string> {
    return stage1_backend_api_compile_xir_to_llvm(xir, is_release, gc_kind)
}

function compile_xir_to_native(
    xir: Stage1XirProgram,
    is_release: boolean,
    gc_kind: string) -> Result<Bytes, string> {
    return stage1_backend_api_compile_xir_to_native(xir, is_release, gc_kind)
}

function jit_run_xir(
    xir: Stage1XirProgram,
    is_release: boolean,
    gc_kind: string) -> Result<integer, string> {
    return stage1_backend_api_jit_run_xir(xir, is_release, gc_kind)
}
