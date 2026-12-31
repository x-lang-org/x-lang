// X stage1 self-hosting compiler: direct native Linux ELF linkage (module stage1_native_link_elf)
//
// Links the SysV x86_64 machine code produced by stage1_native into a static
// ELF64 executable with stage1_emit_elf.  No C compiler, assembler, linker,
// libc, or C runtime is involved.
//
// The executable entry is a `_start` stub prepended to `.text`:
//   - When program.init_body is empty (14 bytes):
//       call main
//       mov edi, eax        ; or `xor edi, edi` for a float main
//       mov eax, 60        ; exit
//       syscall
//   - When program.init_body is non-empty (19 bytes):
//       call __x_native_init
//       call main
//       mov edi, eax        ; or `xor edi, edi` for a float main
//       mov eax, 231       ; exit_group
//       syscall
// The stub runs on the kernel-provided 16-byte-aligned stack; each `call`
// establishes the SysV function-entry alignment (rsp % 16 == 8) expected by
// generated functions, and the return value of main becomes the process exit
// status through the Linux exit/exit_group syscall.  When main's return kind
// is sk_float, its raw-bit result is ignored and the stub sets status 0 with
// `xor edi, edi` (matching the LLVM prototype's wrapper); the stub size is
// unchanged.  `nlo_main_offset` is main's offset within the compiled function
// code (after the stub); `nlo_entry_offset` is main's offset in the final
// `.text` section (stub size + nlo_main_offset), matching the existing field
// meaning.
// When the program uses the heap (wave 8), a 35-byte (+5 with init_body) heap
// `_start` stub is prepended instead: it saves the process-entry rsp in the GC
// state's stack_top slot (mov r10, rsp; mov r11, heap_state; mov [r11], r10),
// calls __x_native_gc_init, optionally calls __x_native_init, calls main, and
// exits with main's eax (or 0 for a float main) via exit(60)/exit_group(231).
//
// Scope is the scalar/string/record XIR subset accepted by stage1_native for
// nt_linux (int/bool/char/float slots, parameters, returns and locals, control
// flow, internal calls with any number of arguments including 5+ stack
// parameters at [rbp + 16 + 8*(i-4)], SSE2 float arithmetic/comparisons and
// int<->float conversions, string constants, program globals, init_body,
// `print`, `write_string`, `exit_program`, `i_typed_string_get`, string
// concatenation (`i_concat_string` / string `+`), string slices
// (`i_slice_get`), string identity `i_to_string_value` and heap-allocated
// records (`i_record_new`, `i_typed_field_get`, `i_typed_field_set`)).  String
// constants live in a `.rodata` segment as `{ u64 len; bytes padded to 8 }`
// objects; globals (int/bool/char/float/string 8-byte slots) live in a
// zero-initialized writable `.data` segment (8 bytes per global, 8-byte
// aligned).  Programs using string concat/slice or record construction also
// get the stage1_native GC runtime helpers (__x_native_gc_init,
// __x_native_gc_collect, the GC allocator wrappers, the __x_native_gc_runtime
// blob plus concat/slice helpers when used); the GC allocator uses inline
// Linux mmap(2) syscalls (no imports) and the linkers reserve a 256-byte
// heap/GC state block in a zero-initialized writable `.data` segment (appended
// after globals, or the sole `.data` payload when there are no globals).
// Programs without heap operations (no concat/slice and no record
// construction) emit no GC helpers or heap state, so existing images stay
// byte-stable.  Code loads absolute addresses,
// so linking compiles in a deterministic fixed-point pass (compute
// `.rodata`/`.data` addresses from a placeholder image, then recompile with
// those addresses).  `print` and `write_string` compile to inline write(2)
// syscalls in stage1_native, `exit_program` to an inline exit_group(231)
// syscall, and `i_typed_string_get` to inline UTF-8 decoding; no imports or
// libc are needed.
//
// Public API:
//   stage1_native_link_elf_link(program, base = 0x400000)
//       -> Result<Stage1NativeElfLinkOutput, Stage1NativeElfLinkError>
//   stage1_native_link_elf_error_text(err) -> string

module stage1_native_link_elf

import bytes
import stage1_emit_elf
import stage1_native
import stage1_xir

constant STAGE1_NATIVE_LINK_ELF_DEFAULT_BASE = 0x400000
constant STAGE1_NATIVE_LINK_ELF_STUB_SIZE = 14
// call rel32 init; call rel32 main; mov edi,eax; mov eax,231; syscall
constant STAGE1_NATIVE_LINK_ELF_INIT_STUB_SIZE = 19
// Heap-enabled _start stub (emitted whenever the program uses the GC heap):
//   mov r10, rsp                      49 89 E2   (3)  ; process-entry rsp
//   mov r11, imm64 heap_state_address 49 BB +8  (10)
//   mov [r11], r10                    4D 89 13   (3)  ; state.stack_top
//   call rel32 __x_native_gc_init     E8 +4      (5)
//   call rel32 __x_native_init        E8 +4      (5)  ; only with init_body
//   call rel32 main                   E8 +4      (5)
//   mov edi,eax | xor edi,edi         2
//   mov eax, 60 | 231                 B8 +4      (5)
//   syscall                           0F 05      (2)
constant STAGE1_NATIVE_LINK_ELF_HEAP_STUB_BASE = 35
constant STAGE1_NATIVE_LINK_ELF_HEAP_INIT_EXTRA = 5

choice Stage1NativeElfLinkErrorKind {
    nle_native,
    nle_elf,
    nle_unsupported,
}

record Stage1NativeElfLinkError {
    kind: Stage1NativeElfLinkErrorKind,
    message: string,
}

record Stage1NativeElfLinkOutput {
    nlo_image: Bytes,
    nlo_base: integer,
    nlo_code_size: integer,
    nlo_main_offset: integer,
    nlo_entry_offset: integer,
}

function stage1_native_link_elf_link_mode(program: Stage1XirProgram, is_release: boolean, base: integer = STAGE1_NATIVE_LINK_ELF_DEFAULT_BASE) -> Result<Stage1NativeElfLinkOutput, Stage1NativeElfLinkError> {
    return stage1_native_link_elf_link(program, base, is_release)
}

function stage1_native_link_elf_error_text(err: Stage1NativeElfLinkError) -> string {
    when err.kind is {
        Stage1NativeElfLinkErrorKind.nle_native => {
            return "native lowering: " + err.message
        }
        Stage1NativeElfLinkErrorKind.nle_elf => {
            return "ELF image: " + err.message
        }
        Stage1NativeElfLinkErrorKind.nle_unsupported => {
            return "native ELF link: " + err.message
        }
    }
    return err.message
}

function stage1_native_link_elf_append_u32(mutable out: Bytes, value: integer) {
    bytes.append(out, value & 255)
    bytes.append(out, (value >> 8) & 255)
    bytes.append(out, (value >> 16) & 255)
    bytes.append(out, (value >> 24) & 255)
}

function stage1_native_link_elf_append_u64(mutable out: Bytes, value: integer) {
    stage1_native_link_elf_append_u32(out, value & 4294967295)
    stage1_native_link_elf_append_u32(out, (value >> 32) & 4294967295)
}

function stage1_native_link_elf_heap_stub_size(has_init: boolean) -> integer {
    let mutable size = STAGE1_NATIVE_LINK_ELF_HEAP_STUB_BASE
    if has_init then { size += STAGE1_NATIVE_LINK_ELF_HEAP_INIT_EXTRA }
    return size
}

function stage1_native_link_elf_stub_size(has_init: boolean, uses_heap: boolean) -> integer {
    if uses_heap then {
        return stage1_native_link_elf_heap_stub_size(has_init)
    }
    if has_init then { return STAGE1_NATIVE_LINK_ELF_INIT_STUB_SIZE }
    return STAGE1_NATIVE_LINK_ELF_STUB_SIZE
}

function stage1_native_link_elf_main_is_float(program: Stage1XirProgram) -> boolean {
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

function stage1_native_link_elf_stub(main_offset: integer, zero_status: boolean) -> Bytes {
    // call rel32 main: target is STUB_SIZE + main_offset, next instruction is 5.
    let rel = STAGE1_NATIVE_LINK_ELF_STUB_SIZE + main_offset - 5
    let mutable stub = bytes.new(STAGE1_NATIVE_LINK_ELF_STUB_SIZE)
    bytes.append(stub, 0xE8)
    stage1_native_link_elf_append_u32(stub, rel)
    if zero_status then {
        // xor edi, edi (ignore float main's raw-bit result)
        bytes.append(stub, 0x31)
        bytes.append(stub, 0xFF)
    } else {
        // mov edi, eax
        bytes.append(stub, 0x89)
        bytes.append(stub, 0xC7)
    }
    bytes.append(stub, 0xB8)
    bytes.append(stub, 0x3C)
    bytes.append(stub, 0x00)
    bytes.append(stub, 0x00)
    bytes.append(stub, 0x00)
    bytes.append(stub, 0x0F)
    bytes.append(stub, 0x05)
    return stub
}

// Stub prepended at offset 0 when init_body is non-empty.  Compiled code
// starts at STAGE1_NATIVE_LINK_ELF_INIT_STUB_SIZE, so the call targets are
// STUB_SIZE + init_offset / STUB_SIZE + main_offset.  After main returns, its
// eax becomes edi and exit_group(231) terminates the process; for a float main
// `xor edi, edi` sets status 0 instead (same stub size).
function stage1_native_link_elf_init_stub(init_offset: integer, main_offset: integer, zero_status: boolean) -> Bytes {
    let mutable stub = bytes.new(STAGE1_NATIVE_LINK_ELF_INIT_STUB_SIZE)
    // call rel32 init (next instruction at offset 5)
    bytes.append(stub, 0xE8)
    stage1_native_link_elf_append_u32(
        stub, STAGE1_NATIVE_LINK_ELF_INIT_STUB_SIZE + init_offset - 5)
    // call rel32 main (instruction at offset 5, next at offset 10)
    bytes.append(stub, 0xE8)
    stage1_native_link_elf_append_u32(
        stub, STAGE1_NATIVE_LINK_ELF_INIT_STUB_SIZE + main_offset - 10)
    if zero_status then {
        // xor edi, edi
        bytes.append(stub, 0x31)
        bytes.append(stub, 0xFF)
    } else {
        // mov edi, eax
        bytes.append(stub, 0x89)
        bytes.append(stub, 0xC7)
    }
    // mov eax, 231 (SYS_exit_group); syscall
    bytes.append(stub, 0xB8)
    stage1_native_link_elf_append_u32(stub, 231)
    bytes.append(stub, 0x0F)
    bytes.append(stub, 0x05)
    return stub
}

// Heap-enabled _start stub: records the process-entry rsp in the GC state's
// stack_top slot, initializes the collector once, optionally runs init_body,
// then calls main and exits with its eax (or 0 for a float main).
function stage1_native_link_elf_heap_stub(
    gc_init_offset: integer,
    init_offset: integer,
    main_offset: integer,
    has_init: boolean,
    zero_status: boolean,
    heap_state_address: integer) -> Bytes {
    let stub_size = stage1_native_link_elf_heap_stub_size(has_init)
    let mutable stub = bytes.new(stub_size)
    // mov r10, rsp
    bytes.append(stub, 0x49)
    bytes.append(stub, 0x89)
    bytes.append(stub, 0xE2)
    // mov r11, imm64 heap_state_address
    bytes.append(stub, 0x49)
    bytes.append(stub, 0xBB)
    stage1_native_link_elf_append_u64(stub, heap_state_address)
    // mov [r11], r10
    bytes.append(stub, 0x4D)
    bytes.append(stub, 0x89)
    bytes.append(stub, 0x13)
    // call rel32 __x_native_gc_init (compiled code starts at stub_size)
    bytes.append(stub, 0xE8)
    stage1_native_link_elf_append_u32(stub, stub_size + gc_init_offset - (bytes.length(stub) + 4))
    if has_init then {
        // call rel32 __x_native_init
        bytes.append(stub, 0xE8)
        stage1_native_link_elf_append_u32(stub, stub_size + init_offset - (bytes.length(stub) + 4))
    }
    // call rel32 main
    bytes.append(stub, 0xE8)
    stage1_native_link_elf_append_u32(stub, stub_size + main_offset - (bytes.length(stub) + 4))
    if zero_status then {
        // xor edi, edi (ignore float main's raw-bit result)
        bytes.append(stub, 0x31)
        bytes.append(stub, 0xFF)
    } else {
        // mov edi, eax
        bytes.append(stub, 0x89)
        bytes.append(stub, 0xC7)
    }
    // mov eax, 231 (init_body present) or 60 (no init); syscall
    let mutable sysno = 60
    if has_init then { sysno = 231 }
    bytes.append(stub, 0xB8)
    stage1_native_link_elf_append_u32(stub, sysno)
    bytes.append(stub, 0x0F)
    bytes.append(stub, 0x05)
    return stub
}

function stage1_native_link_elf_compile(
    program: Stage1XirProgram,
    string_address: integer,
    globals_address: integer,
    heap_state_address: integer,
    is_release: boolean = false) -> Result<Stage1NativeProgram, Stage1NativeElfLinkError> {
    let mutable compiled = Stage1NativeProgram(
        np_target: Stage1NativeTarget.nt_linux,
        np_code: bytes.new(0),
        np_functions: [],
        np_main_name: "",
        np_main_offset: -1,
        np_external_calls: [])
    when stage1_native.compile_program_with_heap_addresses_mode(
        program, Stage1NativeTarget.nt_linux, string_address, globals_address, heap_state_address, is_release) is {
        Result.ok(value: c) => { compiled = c }
        Result.error(problem: e) => {
            return Result.error(problem: Stage1NativeElfLinkError(
                kind: Stage1NativeElfLinkErrorKind.nle_native,
                message: e.message))
        }
    }
    if compiled.np_external_calls.length() > 0 then {
        return Result.error(problem: Stage1NativeElfLinkError(
            kind: Stage1NativeElfLinkErrorKind.nle_unsupported,
            message: "external native calls are not supported by the Linux ELF linker"))
    }
    return Result.ok(value: compiled)
}

function stage1_native_link_elf_find_function_offset(compiled: Stage1NativeProgram, name: string) -> Option<integer> {
    let mutable i = 0
    while i < compiled.np_functions.length() {
        if compiled.np_functions[i].nfi_name == name then {
            return Option.some(value: compiled.np_functions[i].nfi_offset)
        }
        i += 1
    }
    return Option.none
}

function stage1_native_link_elf_make_code(
    compiled: Stage1NativeProgram,
    has_init: boolean,
    zero_status: boolean,
    uses_heap: boolean,
    heap_state_address: integer) -> Result<Bytes, Stage1NativeElfLinkError> {
    let mutable stub = bytes.new(0)
    if uses_heap then {
        let mutable gc_init_offset = -1
        when stage1_native_link_elf_find_function_offset(compiled, "__x_native_gc_init") is {
            Option.some(value: off) => { gc_init_offset = off }
            Option.none => {
                return Result.error(problem: Stage1NativeElfLinkError(
                    kind: Stage1NativeElfLinkErrorKind.nle_unsupported,
                    message: "compiled GC init helper `__x_native_gc_init` is missing"))
            }
        }
        let mutable init_offset = -1
        if has_init then {
            when stage1_native_link_elf_find_function_offset(compiled, "__x_native_init") is {
                Option.some(value: off) => { init_offset = off }
                Option.none => {
                    return Result.error(problem: Stage1NativeElfLinkError(
                        kind: Stage1NativeElfLinkErrorKind.nle_unsupported,
                        message: "compiled init function `__x_native_init` is missing"))
                }
            }
        }
        stub = stage1_native_link_elf_heap_stub(
            gc_init_offset, init_offset, compiled.np_main_offset,
            has_init, zero_status, heap_state_address)
    } else if has_init then {
        let mutable init_offset = -1
        when stage1_native_link_elf_find_function_offset(compiled, "__x_native_init") is {
            Option.some(value: off) => { init_offset = off }
            Option.none => {
                return Result.error(problem: Stage1NativeElfLinkError(
                    kind: Stage1NativeElfLinkErrorKind.nle_unsupported,
                    message: "compiled init function `__x_native_init` is missing"))
            }
        }
        stub = stage1_native_link_elf_init_stub(init_offset, compiled.np_main_offset, zero_status)
    } else {
        stub = stage1_native_link_elf_stub(compiled.np_main_offset, zero_status)
    }
    let mutable code = bytes.new(bytes.length(stub) + bytes.length(compiled.np_code))
    bytes.append_bytes(code, stub)
    bytes.append_bytes(code, compiled.np_code)
    return Result.ok(value: code)
}

function stage1_native_link_elf_build_image(
    base: integer,
    code: Bytes,
    payload: Bytes,
    has_payload: boolean,
    data_payload: Bytes,
    has_data: boolean) -> Result<Bytes, Stage1NativeElfLinkError> {
    let mutable builder = stage1_emit_elf.new()
    when stage1_emit_elf.new_with_base(base) is {
        Result.ok(value: b) => { builder = b }
        Result.error(problem: e) => {
            return Result.error(problem: Stage1NativeElfLinkError(
                kind: Stage1NativeElfLinkErrorKind.nle_elf,
                message: stage1_emit_elf.error_text(e)))
        }
    }
    when stage1_emit_elf.add_section(builder, ".text", code, true, false) is {
        Result.error(problem: e) => {
            return Result.error(problem: Stage1NativeElfLinkError(
                kind: Stage1NativeElfLinkErrorKind.nle_elf,
                message: stage1_emit_elf.error_text(e)))
        }
        Result.ok(value: _) => { }
    }
    if has_payload then {
        when stage1_emit_elf.add_section(builder, ".rodata", payload, false, false) is {
            Result.error(problem: e) => {
                return Result.error(problem: Stage1NativeElfLinkError(
                    kind: Stage1NativeElfLinkErrorKind.nle_elf,
                    message: stage1_emit_elf.error_text(e)))
            }
            Result.ok(value: _) => { }
        }
    }
    if has_data then {
        when stage1_emit_elf.add_section_aligned(builder, ".data", data_payload, false, true, 8) is {
            Result.error(problem: e) => {
                return Result.error(problem: Stage1NativeElfLinkError(
                    kind: Stage1NativeElfLinkErrorKind.nle_elf,
                    message: stage1_emit_elf.error_text(e)))
            }
            Result.ok(value: _) => { }
        }
    }
    when stage1_emit_elf.build_image(builder) is {
        Result.ok(value: image) => { return Result.ok(value: image) }
        Result.error(problem: e) => {
            return Result.error(problem: Stage1NativeElfLinkError(
                kind: Stage1NativeElfLinkErrorKind.nle_elf,
                message: stage1_emit_elf.error_text(e)))
        }
    }
    return Result.error(problem: Stage1NativeElfLinkError(
        kind: Stage1NativeElfLinkErrorKind.nle_unsupported,
        message: "unreachable"))
}

// Reads sh_addr of section index `index` from an ELF64 image:
// e_shoff at 40, section header i at shoff + i*64, sh_addr at +16.
function stage1_native_link_elf_section_addr(image: Bytes, index: integer) -> Option<integer> {
    when stage1_emit_elf.read_u64(image, 40) is {
        Option.some(value: shoff) => {
            return stage1_emit_elf.read_u64(image, shoff + index * 64 + 16)
        }
        Option.none => { }
    }
    return Option.none
}

function stage1_native_link_elf_link(mutable program: Stage1XirProgram, base: integer = STAGE1_NATIVE_LINK_ELF_DEFAULT_BASE, is_release: boolean = false) -> Result<Stage1NativeElfLinkOutput, Stage1NativeElfLinkError> {
    program = stage1_native.prune_program(program)
    let string_table = stage1_native.collect_strings(program)
    let pool = stage1_native.string_pool_bytes(string_table)
    let pool_size = bytes.length(pool)
    let has_payload = pool_size > 0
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
    let has_data = has_globals or uses_heap
    let has_init = program.init_body.length() > 0
    let float_main = stage1_native_link_elf_main_is_float(program)
    let mutable compiled = Stage1NativeProgram(
        np_target: Stage1NativeTarget.nt_linux,
        np_code: bytes.new(0),
        np_functions: [],
        np_main_name: "",
        np_main_offset: -1,
        np_external_calls: [])
    let mutable image = bytes.new(0)
    let mutable final_code_size = 0
    if not has_payload and not has_data then {
        when stage1_native_link_elf_compile(program, 0, 0, 0, is_release) is {
            Result.ok(value: c) => { compiled = c }
            Result.error(problem: e) => { return Result.error(problem: e) }
        }
        let mutable code = bytes.new(0)
        when stage1_native_link_elf_make_code(compiled, has_init, float_main, false, 0) is {
            Result.ok(value: c) => { code = c }
            Result.error(problem: e) => { return Result.error(problem: e) }
        }
        when stage1_native_link_elf_build_image(base, code, pool, false, data_payload, false) is {
            Result.ok(value: img) => { image = img }
            Result.error(problem: e) => { return Result.error(problem: e) }
        }
        final_code_size = bytes.length(code)
    } else {
        // Pass 1: placeholder data/heap addresses; layout gives the real
        // `.rodata` and `.data` addresses.  Code size is independent of the
        // address (always imm64).
        let mutable placeholder_string = 0
        if has_payload then {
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
        when stage1_native_link_elf_compile(program, placeholder_string, placeholder_globals, placeholder_heap, is_release) is {
            Result.ok(value: c) => { compiled = c }
            Result.error(problem: e) => { return Result.error(problem: e) }
        }
        let mutable placeholder_code = bytes.new(0)
        when stage1_native_link_elf_make_code(compiled, has_init, float_main, uses_heap, 0) is {
            Result.ok(value: c) => { placeholder_code = c }
            Result.error(problem: e) => { return Result.error(problem: e) }
        }
        let mutable placeholder_image = bytes.new(0)
        when stage1_native_link_elf_build_image(base, placeholder_code, pool, has_payload, data_payload, has_data) is {
            Result.ok(value: img) => { placeholder_image = img }
            Result.error(problem: e) => { return Result.error(problem: e) }
        }
        let mutable rodata_addr = 0
        if has_payload then {
            when stage1_native_link_elf_section_addr(placeholder_image, 2) is {
                Option.some(value: a) => { rodata_addr = a }
                Option.none => {
                    return Result.error(problem: Stage1NativeElfLinkError(
                        kind: Stage1NativeElfLinkErrorKind.nle_elf,
                        message: "cannot read .rodata address from placeholder ELF image"))
                }
            }
        }
        let mutable data_sec_addr = 0
        if has_data then {
            let mutable data_index = 2
            if has_payload then {
                data_index = 3
            }
            when stage1_native_link_elf_section_addr(placeholder_image, data_index) is {
                Option.some(value: a) => { data_sec_addr = a }
                Option.none => {
                    return Result.error(problem: Stage1NativeElfLinkError(
                        kind: Stage1NativeElfLinkErrorKind.nle_elf,
                        message: "cannot read .data address from placeholder ELF image"))
                }
            }
        }
        let mutable globals_addr = 0
        if has_globals then {
            globals_addr = data_sec_addr
        }
        let mutable heap_addr = 0
        if uses_heap then {
            heap_addr = data_sec_addr + globals_size
        }
        // Pass 2: compile with the real addresses and verify the rebuilt
        // layout keeps them at the same addresses.
        when stage1_native_link_elf_compile(program, rodata_addr, globals_addr, heap_addr, is_release) is {
            Result.ok(value: c) => { compiled = c }
            Result.error(problem: e) => { return Result.error(problem: e) }
        }
        let mutable code = bytes.new(0)
        when stage1_native_link_elf_make_code(compiled, has_init, float_main, uses_heap, heap_addr) is {
            Result.ok(value: c) => { code = c }
            Result.error(problem: e) => { return Result.error(problem: e) }
        }
        when stage1_native_link_elf_build_image(base, code, pool, has_payload, data_payload, has_data) is {
            Result.ok(value: img) => { image = img }
            Result.error(problem: e) => { return Result.error(problem: e) }
        }
        final_code_size = bytes.length(code)
        let mutable final_rodata = 0
        if has_payload then {
            when stage1_native_link_elf_section_addr(image, 2) is {
                Option.some(value: a) => { final_rodata = a }
                Option.none => {
                    return Result.error(problem: Stage1NativeElfLinkError(
                        kind: Stage1NativeElfLinkErrorKind.nle_elf,
                        message: "cannot read .rodata address from final ELF image"))
                }
            }
        }
        let mutable final_data = 0
        if has_data then {
            let mutable data_index = 2
            if has_payload then {
                data_index = 3
            }
            when stage1_native_link_elf_section_addr(image, data_index) is {
                Option.some(value: a) => { final_data = a }
                Option.none => {
                    return Result.error(problem: Stage1NativeElfLinkError(
                        kind: Stage1NativeElfLinkErrorKind.nle_elf,
                        message: "cannot read .data address from final ELF image"))
                }
            }
        }
        if final_rodata != rodata_addr or final_data != data_sec_addr then {
            // Layout shifted; compile once more against the final addresses.
            let mutable final_globals = 0
            if has_globals then {
                final_globals = final_data
            }
            let mutable final_heap = 0
            if uses_heap then {
                final_heap = final_data + globals_size
            }
            when stage1_native_link_elf_compile(program, final_rodata, final_globals, final_heap, is_release) is {
                Result.ok(value: c) => { compiled = c }
                Result.error(problem: e) => { return Result.error(problem: e) }
            }
            let mutable code2 = bytes.new(0)
            when stage1_native_link_elf_make_code(compiled, has_init, float_main, uses_heap, final_heap) is {
                Result.ok(value: c) => { code2 = c }
                Result.error(problem: e) => { return Result.error(problem: e) }
            }
            when stage1_native_link_elf_build_image(base, code2, pool, has_payload, data_payload, has_data) is {
                Result.ok(value: img) => { image = img }
                Result.error(problem: e) => { return Result.error(problem: e) }
            }
            final_code_size = bytes.length(code2)
        }
    }
    let stub_size = stage1_native_link_elf_stub_size(has_init, uses_heap)
    return Result.ok(value: Stage1NativeElfLinkOutput(
        nlo_image: image,
        nlo_base: base,
        nlo_code_size: final_code_size,
        nlo_main_offset: compiled.np_main_offset,
        nlo_entry_offset: stub_size + compiled.np_main_offset))
}
