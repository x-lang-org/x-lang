// X stage1 self-hosting compiler: direct native executable linking (module stage1_native_link)
//
// Links the x86_64 machine code produced by stage1_native into a complete
// PE32+ image using stage1_emit_pe.  No C compiler, assembler, linker, libc,
// or embedded C runtime is involved.
//
// Scope is the scalar/string/record XIR subset accepted by stage1_native plus
// string literals, `print`, `write_string`, `exit_program`, `i_typed_string_get`,
// string concatenation (`i_concat_string` / string `+`), string slices
// (`i_slice_get`), string identity `i_to_string_value` and heap-allocated
// records (`i_record_new`, `i_typed_field_get`, `i_typed_field_set`) on
// Windows.  This includes float64 (sk_float) slots, parameters, returns,
// locals, globals, init_body and the SSE2 scalar operations accepted by
// stage1_native.  String literals are emitted into a `.rdata` section as
// { u64 length; utf8 bytes; padding }; generated code receives their absolute
// virtual address (the image is loaded at the fixed PE image base and carries
// no relocations).  The `print` builtin calls a generated Win64 helper that
// imports only kernel32!GetStdHandle and kernel32!WriteFile and writes the
// string bytes followed by one `\n`; `write_string` uses a separate generated
// helper importing the same two symbols and writes the bytes without a newline;
// `exit_program` calls a generated helper importing kernel32!ExitProcess.
// Each helper matches the corresponding C runtime builtin semantics.
// `i_typed_string_get` is emitted inline (no imports).  Programs using string
// concat/slice or record construction also get the stage1_native GC runtime
// helpers (__x_native_gc_init, __x_native_gc_collect, the GC allocator
// wrappers, the __x_native_gc_runtime blob plus concat/slice helpers when
// used); __x_native_gc_init imports kernel32!VirtualAlloc (its only heap
// import) and the linkers reserve a 256-byte heap/GC state block in a
// zero-initialized writable `.data` section (appended after globals, or the
// sole `.data` payload when there are no globals).  Programs without heap
// operations (no concat/slice and no record construction) emit no GC helpers,
// state or VirtualAlloc import, so existing images stay byte-stable.
//
// The PE entry point is the compiled `main` function when init_body is empty,
// main does not return a float, and the program does not use the heap.  When
// program.init_body is non-empty, a 19-byte entry stub is appended to `.text`
// and becomes the PE entry point:
//   sub rsp, 40          ; Win64 shadow space + 8-byte alignment (entry rsp%16==8)
//   call __x_native_init ; run constant initialization once
//   call main            ; propagate main's eax as the process exit code
//   add rsp, 40
//   ret
// When main's return kind is sk_float, its raw-bit result is ignored and the
// process exit status is 0 (matching the LLVM prototype's wrapper): the init
// stub grows to 21 bytes with `xor eax, eax` after `call main`, or, without
// init_body, a 16-byte stub (`sub rsp, 40; call main; xor eax, eax; add rsp,
// 40; ret`) is appended and used as the entry point.
// When the program uses the heap (wave 8), a 37-byte (+5 with init_body, +2
// for a float main) heap entry stub is always appended: it stores the
// process-entry rsp in the GC state's stack_top slot (mov rcx, heap_state;
// mov [rcx], rax), calls __x_native_gc_init, optionally calls
// __x_native_init, calls main, and returns main's eax (or 0 for a float main).
// `nlo_entry_rva` is the loader entry RVA (stub when present, otherwise main);
// `nlo_main_offset` is always main's offset within the compiled function code
// (the stub, when present, is appended after it).
// `nlo_data_rva` is the RVA of the first data section (`.rdata` string pool
// when present, otherwise `.data`); `nlo_data_size` is the combined payload
// size of `.rdata` and `.data` (globals plus, when used, the 256-byte heap/GC
// state; unchanged for programs without globals or heap operations).  Program
// globals (int/bool/char/float/string slots) live in a zero-initialized
// writable `.data` section aligned to 8 bytes (8 bytes per global); string
// literals stay in `.rdata`.
//
// Public API:
//   stage1_native_link_pe(program, base_rva = 0x1000)
//       -> Result<Stage1NativeLinkOutput, Stage1NativeLinkError>
//   stage1_native_link_error_text(err) -> string
//
// Output is deterministic: identical input and target produce identical bytes.

module stage1_native_link

import bytes
import stage1_emit_pe
import stage1_native
import stage1_xir

constant STAGE1_NATIVE_LINK_IMAGE_BASE = 0x140000000
constant STAGE1_NATIVE_LINK_SECTION_ALIGNMENT = 0x1000
// sub rsp,40; call rel32; call rel32; add rsp,40; ret
constant STAGE1_NATIVE_LINK_PE_INIT_STUB_SIZE = 19
// sub rsp,40; call rel32; call rel32; xor eax,eax; add rsp,40; ret
constant STAGE1_NATIVE_LINK_PE_FLOAT_INIT_STUB_SIZE = 21
// sub rsp,40; call rel32; xor eax,eax; add rsp,40; ret
constant STAGE1_NATIVE_LINK_PE_FLOAT_MAIN_STUB_SIZE = 16
// Heap-enabled entry stubs (emitted whenever the program uses the GC heap).
// Layout (Win64):
//   sub rsp,40                        4
//   lea rax,[rsp+40]                  5   ; process-entry rsp
//   mov rcx, heap_state_address      10   ; imm64
//   mov [rcx], rax                    3   ; state.stack_top = entry rsp
//   call __x_native_gc_init           5
//   call __x_native_init              5   ; only with init_body
//   call main                         5
//   xor eax,eax                       2   ; only for a float main
//   add rsp,40                        4
//   ret                               1
constant STAGE1_NATIVE_LINK_PE_HEAP_STUB_BASE = 37
constant STAGE1_NATIVE_LINK_PE_HEAP_INIT_EXTRA = 5
constant STAGE1_NATIVE_LINK_PE_HEAP_FLOAT_EXTRA = 2

choice Stage1NativeLinkErrorKind {
    nle_native,
    nle_pe,
    nle_unsupported,
}

record Stage1NativeLinkError {
    kind: Stage1NativeLinkErrorKind,
    message: string,
}

record Stage1NativeLinkOutput {
    nlo_image: Bytes,
    nlo_entry_rva: integer,
    nlo_code_rva: integer,
    nlo_code_size: integer,
    nlo_main_offset: integer,
    nlo_data_rva: integer,
    nlo_data_size: integer,
    nlo_import_count: integer,
}

function stage1_native_link_error_text(err: Stage1NativeLinkError) -> string {
    when err.kind is {
        Stage1NativeLinkErrorKind.nle_native => {
            return "native lowering: " + err.message
        }
        Stage1NativeLinkErrorKind.nle_pe => {
            return "PE image: " + err.message
        }
        Stage1NativeLinkErrorKind.nle_unsupported => {
            return "native link: " + err.message
        }
    }
    return err.message
}

function stage1_native_link_align_up(value: integer, alignment: integer) -> integer {
    return ((value + alignment - 1) / alignment) * alignment
}

function stage1_native_link_name_index(names: [string], name: string) -> integer {
    let mutable i = 0
    while i < names.length() {
        if names[i] == name then {
            return i
        }
        i += 1
    }
    return -1
}

function stage1_native_link_patch_i32(data: Bytes, offset: integer, value: integer) {
    bytes.set(data, offset, value & 255)
    bytes.set(data, offset + 1, (value >> 8) & 255)
    bytes.set(data, offset + 2, (value >> 16) & 255)
    bytes.set(data, offset + 3, (value >> 24) & 255)
}

function stage1_native_link_append_i32(mutable out: Bytes, value: integer) {
    bytes.append(out, value & 255)
    bytes.append(out, (value >> 8) & 255)
    bytes.append(out, (value >> 16) & 255)
    bytes.append(out, (value >> 24) & 255)
}

function stage1_native_link_append_u64(mutable out: Bytes, value: integer) {
    stage1_native_link_append_i32(out, value & 4294967295)
    stage1_native_link_append_i32(out, (value >> 32) & 4294967295)
}

function stage1_native_link_compile_pe(
    program: Stage1XirProgram,
    string_address: integer,
    globals_address: integer,
    heap_state_address: integer,
    is_release: boolean = false) -> Result<Stage1NativeProgram, Stage1NativeLinkError> {
    when stage1_native.compile_program_with_heap_addresses_mode(
        program, Stage1NativeTarget.nt_windows, string_address, globals_address, heap_state_address, is_release) is {
        Result.ok(value: c) => { return Result.ok(value: c) }
        Result.error(problem: e) => {
            return Result.error(problem: Stage1NativeLinkError(
                kind: Stage1NativeLinkErrorKind.nle_native,
                message: e.message))
        }
    }
    return Result.error(problem: Stage1NativeLinkError(
        kind: Stage1NativeLinkErrorKind.nle_native,
        message: "unreachable"))
}

function stage1_native_link_find_function_offset(compiled: Stage1NativeProgram, name: string) -> Option<integer> {
    let mutable i = 0
    while i < compiled.np_functions.length() {
        if compiled.np_functions[i].nfi_name == name then {
            return Option.some(value: compiled.np_functions[i].nfi_offset)
        }
        i += 1
    }
    return Option.none
}

function stage1_native_link_main_is_float(program: Stage1XirProgram) -> boolean {
    let mutable i = 0
    while i < program.functions.length() {
        if program.functions[i].xname == program.main_name then {
            when program.functions[i].xret_kind is {
                Stage1XirScalarKind.sk_float => { return true }
                _ => { return false }
            }
            return false
        }
        i += 1
    }
    return false
}

// Win64 entry stub for programs with init_body: keeps rsp 16-byte aligned at
// calls (loader entry rsp%16==8; sub 40 -> 0; call pushes 8 -> callee sees 8),
// allocates the 32-byte shadow space, calls init then main, and returns main's
// eax to the loader.  When zero_status is true (float main), `xor eax, eax`
// after the main call makes the process exit status 0.
function stage1_native_link_pe_init_stub(init_offset: integer, main_offset: integer, stub_offset: integer, zero_status: boolean) -> Bytes {
    let mutable size = STAGE1_NATIVE_LINK_PE_INIT_STUB_SIZE
    if zero_status then {
        size = STAGE1_NATIVE_LINK_PE_FLOAT_INIT_STUB_SIZE
    }
    let mutable stub = bytes.new(size)
    // sub rsp, 40
    bytes.append(stub, 0x48)
    bytes.append(stub, 0x83)
    bytes.append(stub, 0xEC)
    bytes.append(stub, 0x28)
    // call rel32 init (instruction at stub_offset+4, next at +9)
    bytes.append(stub, 0xE8)
    stage1_native_link_append_i32(stub, init_offset - (stub_offset + 9))
    // call rel32 main (instruction at stub_offset+9, next at +14)
    bytes.append(stub, 0xE8)
    stage1_native_link_append_i32(stub, main_offset - (stub_offset + 14))
    if zero_status then {
        // xor eax, eax (ignore float main's raw-bit result)
        bytes.append(stub, 0x31)
        bytes.append(stub, 0xC0)
    }
    // add rsp, 40; ret
    bytes.append(stub, 0x48)
    bytes.append(stub, 0x83)
    bytes.append(stub, 0xC4)
    bytes.append(stub, 0x28)
    bytes.append(stub, 0xC3)
    return stub
}

// Win64 entry stub for a float main with no init_body: calls main, discards
// its raw-bit float result, and returns exit status 0 to the loader.
function stage1_native_link_pe_float_main_stub(main_offset: integer, stub_offset: integer) -> Bytes {
    let mutable stub = bytes.new(STAGE1_NATIVE_LINK_PE_FLOAT_MAIN_STUB_SIZE)
    // sub rsp, 40
    bytes.append(stub, 0x48)
    bytes.append(stub, 0x83)
    bytes.append(stub, 0xEC)
    bytes.append(stub, 0x28)
    // call rel32 main (instruction at stub_offset+4, next at +9)
    bytes.append(stub, 0xE8)
    stage1_native_link_append_i32(stub, main_offset - (stub_offset + 9))
    // xor eax, eax
    bytes.append(stub, 0x31)
    bytes.append(stub, 0xC0)
    // add rsp, 40; ret
    bytes.append(stub, 0x48)
    bytes.append(stub, 0x83)
    bytes.append(stub, 0xC4)
    bytes.append(stub, 0x28)
    bytes.append(stub, 0xC3)
    return stub
}

function stage1_native_link_pe_heap_stub_size(has_init: boolean, zero_status: boolean) -> integer {
    let mutable size = STAGE1_NATIVE_LINK_PE_HEAP_STUB_BASE
    if has_init then { size += STAGE1_NATIVE_LINK_PE_HEAP_INIT_EXTRA }
    if zero_status then { size += STAGE1_NATIVE_LINK_PE_HEAP_FLOAT_EXTRA }
    return size
}

// Heap-enabled Win64 entry stub: records the process-entry rsp in the GC
// state's stack_top slot, initializes the collector once, optionally runs
// init_body, then calls main and returns its eax (or 0 for a float main).
function stage1_native_link_pe_heap_stub(
    gc_init_offset: integer,
    init_offset: integer,
    main_offset: integer,
    stub_offset: integer,
    has_init: boolean,
    zero_status: boolean,
    heap_state_address: integer) -> Bytes {
    let mutable stub = bytes.new(stage1_native_link_pe_heap_stub_size(has_init, zero_status))
    // sub rsp, 40
    bytes.append(stub, 0x48)
    bytes.append(stub, 0x83)
    bytes.append(stub, 0xEC)
    bytes.append(stub, 0x28)
    // lea rax, [rsp+40]
    bytes.append(stub, 0x48)
    bytes.append(stub, 0x8D)
    bytes.append(stub, 0x44)
    bytes.append(stub, 0x24)
    bytes.append(stub, 0x28)
    // mov rcx, imm64 heap_state_address
    bytes.append(stub, 0x48)
    bytes.append(stub, 0xB9)
    stage1_native_link_append_u64(stub, heap_state_address)
    // mov [rcx], rax
    bytes.append(stub, 0x48)
    bytes.append(stub, 0x89)
    bytes.append(stub, 0x01)
    // call rel32 __x_native_gc_init
    bytes.append(stub, 0xE8)
    stage1_native_link_append_i32(stub, gc_init_offset - (stub_offset + bytes.length(stub) + 4))
    if has_init then {
        // call rel32 __x_native_init
        bytes.append(stub, 0xE8)
        stage1_native_link_append_i32(stub, init_offset - (stub_offset + bytes.length(stub) + 4))
    }
    // call rel32 main
    bytes.append(stub, 0xE8)
    stage1_native_link_append_i32(stub, main_offset - (stub_offset + bytes.length(stub) + 4))
    if zero_status then {
        // xor eax, eax (ignore float main's raw-bit result)
        bytes.append(stub, 0x31)
        bytes.append(stub, 0xC0)
    }
    // add rsp, 40; ret
    bytes.append(stub, 0x48)
    bytes.append(stub, 0x83)
    bytes.append(stub, 0xC4)
    bytes.append(stub, 0x28)
    bytes.append(stub, 0xC3)
    return stub
}

function stage1_native_link_pe_at(mutable program: Stage1XirProgram, base_rva: integer, is_release: boolean = false) -> Result<Stage1NativeLinkOutput, Stage1NativeLinkError> {
    program = stage1_native.prune_program(program)
    if base_rva <= 0 or (base_rva % STAGE1_NATIVE_LINK_SECTION_ALIGNMENT) != 0 then {
        return Result.error(problem: Stage1NativeLinkError(
            kind: Stage1NativeLinkErrorKind.nle_unsupported,
            message: "text base RVA must be a positive section-alignment multiple"))
    }
    let string_table = stage1_native.collect_strings(program)
    let pool = stage1_native.string_pool_bytes(string_table)
    let pool_size = bytes.length(pool)
    let has_pool = pool_size > 0
    let globals_data_raw = stage1_native.globals_data(program)
    let globals_size = bytes.length(globals_data_raw)
    let has_globals = globals_size > 0
    let uses_heap = stage1_native.uses_heap(program)
    let heap_state_size = stage1_native.heap_state_size()
    let mutable data_payload = globals_data_raw
    if uses_heap then {
        let mutable combined = bytes.new(0)
        bytes.append_bytes(combined, globals_data_raw)
        let mutable hi = 0
        while hi < heap_state_size {
            bytes.append(combined, 0)
            hi += 1
        }
        data_payload = combined
    }
    let data_payload_size = bytes.length(data_payload)
    let has_data_section = has_globals or uses_heap
    let has_init = program.init_body.length() > 0
    let float_main = stage1_native_link_main_is_float(program)
    let mutable entry_stub_size = 0
    if uses_heap then {
        entry_stub_size = stage1_native_link_pe_heap_stub_size(has_init, float_main)
    } else if has_init then {
        if float_main then {
            entry_stub_size = STAGE1_NATIVE_LINK_PE_FLOAT_INIT_STUB_SIZE
        } else {
            entry_stub_size = STAGE1_NATIVE_LINK_PE_INIT_STUB_SIZE
        }
    } else if float_main then {
        entry_stub_size = STAGE1_NATIVE_LINK_PE_FLOAT_MAIN_STUB_SIZE
    }
    // Pass 1 measures code size with placeholder data addresses.  Imm64 data
    // addresses do not change code length, so pass 2 can use the final
    // `.rdata`/`.data` RVAs derived from it.
    let mutable placeholder_string = 0
    if has_pool then {
        placeholder_string = 1
    }
    let mutable placeholder_globals = 0
    if has_globals then {
        placeholder_globals = 1
    }
    let mutable placeholder_heap = 0
    if uses_heap then {
        placeholder_heap = 1
    }
    let mutable first = Stage1NativeProgram(
        np_target: Stage1NativeTarget.nt_windows,
        np_code: bytes.new(0),
        np_functions: [],
        np_main_name: "",
        np_main_offset: -1,
        np_external_calls: [])
    when stage1_native_link_compile_pe(program, placeholder_string, placeholder_globals, placeholder_heap, is_release) is {
        Result.ok(value: compiled) => { first = compiled }
        Result.error(problem: e) => { return Result.error(problem: e) }
    }
    let compiled_code_size = bytes.length(first.np_code)
    if compiled_code_size == 0 then {
        return Result.error(problem: Stage1NativeLinkError(
            kind: Stage1NativeLinkErrorKind.nle_unsupported,
            message: "compiled program has empty code"))
    }
    let code_size = compiled_code_size + entry_stub_size
    let data_rva = stage1_native_link_align_up(base_rva + code_size, STAGE1_NATIVE_LINK_SECTION_ALIGNMENT)
    let pool_rva = data_rva
    let mutable globals_rva = data_rva
    if has_pool then {
        globals_rva = stage1_native_link_align_up(data_rva + pool_size, STAGE1_NATIVE_LINK_SECTION_ALIGNMENT)
    }
    // The heap/GC state block follows the globals inside the writable .data
    // section (or starts at globals_rva when there are no globals).
    let mutable heap_state_address = 0
    if uses_heap then {
        heap_state_address = STAGE1_NATIVE_LINK_IMAGE_BASE + globals_rva + globals_size
    }
    let mutable compiled = first
    if has_pool or has_data_section then {
        let mutable string_address = 0
        if has_pool then {
            string_address = STAGE1_NATIVE_LINK_IMAGE_BASE + pool_rva
        }
        let mutable globals_address = 0
        if has_globals then {
            globals_address = STAGE1_NATIVE_LINK_IMAGE_BASE + globals_rva
        }
        when stage1_native_link_compile_pe(program, string_address, globals_address, heap_state_address, is_release) is {
            Result.ok(value: compiled2) => {
                if bytes.length(compiled2.np_code) != compiled_code_size then {
                    return Result.error(problem: Stage1NativeLinkError(
                        kind: Stage1NativeLinkErrorKind.nle_unsupported,
                        message: "native code size changed between data-address passes"))
                }
                compiled = compiled2
            }
            Result.error(problem: e) => { return Result.error(problem: e) }
        }
    }
    let mutable code = bytes.copy(compiled.np_code)
    let mutable entry_offset = compiled.np_main_offset
    if uses_heap then {
        // Heap-enabled entry stub: capture stack top, init the collector,
        // optionally run init_body, then call main.
        let mutable gc_init_offset = -1
        when stage1_native_link_find_function_offset(compiled, "__x_native_gc_init") is {
            Option.some(value: off) => { gc_init_offset = off }
            Option.none => {
                return Result.error(problem: Stage1NativeLinkError(
                    kind: Stage1NativeLinkErrorKind.nle_unsupported,
                    message: "compiled GC init helper `__x_native_gc_init` is missing"))
            }
        }
        let mutable init_offset = -1
        if has_init then {
            when stage1_native_link_find_function_offset(compiled, "__x_native_init") is {
                Option.some(value: off) => { init_offset = off }
                Option.none => {
                    return Result.error(problem: Stage1NativeLinkError(
                        kind: Stage1NativeLinkErrorKind.nle_unsupported,
                        message: "compiled init function `__x_native_init` is missing"))
                }
            }
        }
        let stub_offset = compiled_code_size
        let stub = stage1_native_link_pe_heap_stub(
            gc_init_offset, init_offset, compiled.np_main_offset, stub_offset,
            has_init, float_main, heap_state_address)
        if bytes.length(stub) != entry_stub_size then {
            return Result.error(problem: Stage1NativeLinkError(
                kind: Stage1NativeLinkErrorKind.nle_unsupported,
                message: "native heap entry stub size mismatch"))
        }
        bytes.append_bytes(code, stub)
        entry_offset = stub_offset
    } else if has_init then {
        let mutable init_offset = -1
        when stage1_native_link_find_function_offset(compiled, "__x_native_init") is {
            Option.some(value: off) => { init_offset = off }
            Option.none => {
                return Result.error(problem: Stage1NativeLinkError(
                    kind: Stage1NativeLinkErrorKind.nle_unsupported,
                    message: "compiled init function `__x_native_init` is missing"))
            }
        }
        let stub_offset = compiled_code_size
        let stub = stage1_native_link_pe_init_stub(init_offset, compiled.np_main_offset, stub_offset, float_main)
        bytes.append_bytes(code, stub)
        entry_offset = stub_offset
    } else if float_main then {
        let stub_offset = compiled_code_size
        let stub = stage1_native_link_pe_float_main_stub(compiled.np_main_offset, stub_offset)
        bytes.append_bytes(code, stub)
        entry_offset = stub_offset
    }
    if bytes.length(code) != code_size then {
        return Result.error(problem: Stage1NativeLinkError(
            kind: Stage1NativeLinkErrorKind.nle_unsupported,
            message: "native code size mismatch after entry stub"))
    }
    let entry_rva = base_rva + entry_offset
    let mutable import_names: [string] = []
    let mutable ei = 0
    while ei < compiled.np_external_calls.length() {
        let ext = compiled.np_external_calls[ei]
        if ext.nec_name != "GetStdHandle" and ext.nec_name != "WriteFile" and ext.nec_name != "ExitProcess" and ext.nec_name != "VirtualAlloc" then {
            return Result.error(problem: Stage1NativeLinkError(
                kind: Stage1NativeLinkErrorKind.nle_unsupported,
                message: "external symbol `" + ext.nec_name + "` is not supported by the native PE linker"))
        }
        if stage1_native_link_name_index(import_names, ext.nec_name) < 0 then {
            import_names.push(ext.nec_name)
        }
        ei += 1
    }
    let mutable imports: [Stage1EmitPeImport] = []
    if import_names.length() > 0 then {
        imports.push(stage1_emit_pe.kernel32_import(import_names))
    }
    let mutable prelim_sections: [Stage1EmitPeSection] = []
    prelim_sections.push(stage1_emit_pe.code_section(".text", base_rva, code))
    if has_pool then {
        prelim_sections.push(stage1_emit_pe.rdata_section(".rdata", pool_rva, pool))
    }
    if has_data_section then {
        prelim_sections.push(stage1_emit_pe.data_section(".data", globals_rva, data_payload))
    }
    if import_names.length() > 0 then {
        let mutable import_rva = 0
        when stage1_emit_pe.auto_import_rva(prelim_sections) is {
            Result.ok(value: rva) => { import_rva = rva }
            Result.error(problem: e) => {
                return Result.error(problem: Stage1NativeLinkError(
                    kind: Stage1NativeLinkErrorKind.nle_pe,
                    message: e.message))
            }
        }
        let mutable k = 0
        while k < compiled.np_external_calls.length() {
            let ext = compiled.np_external_calls[k]
            let idx = stage1_native_link_name_index(import_names, ext.nec_name)
            let mutable iat_rva = 0
            when stage1_emit_pe.import_iat_rva_at(import_rva, imports, 0, idx) is {
                Result.ok(value: rva) => { iat_rva = rva }
                Result.error(problem: e) => {
                    return Result.error(problem: Stage1NativeLinkError(
                        kind: Stage1NativeLinkErrorKind.nle_pe,
                        message: e.message))
                }
            }
            let next_rva = base_rva + ext.nec_offset + 4
            stage1_native_link_patch_i32(code, ext.nec_offset, iat_rva - next_rva)
            k += 1
        }
    }
    let mutable sections: [Stage1EmitPeSection] = []
    sections.push(stage1_emit_pe.code_section(".text", base_rva, code))
    if has_pool then {
        sections.push(stage1_emit_pe.rdata_section(".rdata", pool_rva, pool))
    }
    if has_data_section then {
        sections.push(stage1_emit_pe.data_section(".data", globals_rva, data_payload))
    }
    when stage1_emit_pe.build(entry_rva, sections, stage1_emit_pe.STAGE1_EMIT_PE_SUBSYSTEM_CONSOLE, imports) is {
        Result.ok(value: image) => {
            return Result.ok(value: Stage1NativeLinkOutput(
                nlo_image: image.image,
                nlo_entry_rva: entry_rva,
                nlo_code_rva: base_rva,
                nlo_code_size: code_size,
                nlo_main_offset: compiled.np_main_offset,
                nlo_data_rva: data_rva,
                nlo_data_size: pool_size + data_payload_size,
                nlo_import_count: import_names.length()))
        }
        Result.error(problem: e) => {
            return Result.error(problem: Stage1NativeLinkError(
                kind: Stage1NativeLinkErrorKind.nle_pe,
                message: e.message))
        }
    }
    return Result.error(problem: Stage1NativeLinkError(
        kind: Stage1NativeLinkErrorKind.nle_unsupported,
        message: "unreachable"))
}

function stage1_native_link_pe(program: Stage1XirProgram, base_rva: integer = 0x1000) -> Result<Stage1NativeLinkOutput, Stage1NativeLinkError> {
    return stage1_native_link_pe_at(program, base_rva, false)
}

function stage1_native_link_pe_mode(program: Stage1XirProgram, is_release: boolean, base_rva: integer = 0x1000) -> Result<Stage1NativeLinkOutput, Stage1NativeLinkError> {
    return stage1_native_link_pe_at(program, base_rva, is_release)
}
