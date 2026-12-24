// X standard library compatibility layer: low-level Win32 FFI primitives
// (module gowinffi)
//
// Genuine wrappers over the runtime dynamic-library FFI, native memory and
// callback primitives.  Provides raw Win32 calling (up to 18 integer/pointer
// arguments), DLL/procedure lookup, LoadCancelIoEx/LoadConnectEx-style lazy
// symbol loading, FormatMessage/LocalFree, Win32 error mapping and helpers
// shared by the gosyswin/gowinsec/gowinnet compatibility modules.

module gowinffi

import bytes
import errors
import format
import strings
import syscall
import utf8

record GowinCallResult {
    r1: integer,
    r2: integer,
    errno: integer,
}

record GowinFfiState {
    kernel32: integer,
    ws2_32: integer,
    mswsock: integer,
    iphlpapi: integer,
    crypt32: integer,
    advapi32: integer,
    netapi32: integer,
    dnsapi: integer,
    userenv: integer,
    shell32: integer,
    cancel_io_ex: integer,
    set_file_completion: integer,
    create_symbolic_link: integer,
    get_addr_info: integer,
    connect_ex: integer,
    call_count: integer,
}

constant GOWINFFI_STATE = GowinFfiState(
    kernel32: 0,
    ws2_32: 0,
    mswsock: 0,
    iphlpapi: 0,
    crypt32: 0,
    advapi32: 0,
    netapi32: 0,
    dnsapi: 0,
    userenv: 0,
    shell32: 0,
    cancel_io_ex: 0,
    set_file_completion: 0,
    create_symbolic_link: 0,
    get_addr_info: 0,
    connect_ex: 0,
    call_count: 0)

// Second return register (RDX) observed after the latest raw Win32 call.
asm(`
.data
.globl gowinffi_last_r2
gowinffi_last_r2:
.quad 0
`)

// ---- UTF-16 / native memory helpers ----------------------------------------

function gowinffi_utf16_units(text: string) -> integer {
    return utf8.utf16_length(text)
}

function gowinffi_alloc_wstr(text: string) -> integer {
    return _runtime_mem_alloc_wstr(text)
}

function gowinffi_alloc_cstr(text: string) -> integer {
    return _runtime_mem_alloc_cstr(text)
}

function gowinffi_free(pointer: integer) {
    if pointer != 0 then {
        _runtime_mem_free(pointer)
    }
}

function gowinffi_read_byte(pointer: integer, offset: integer) -> integer {
    if pointer == 0 then { return 0 }
    let data = _runtime_mem_read(pointer + offset, 1)
    if bytes.length(data) < 1 then { return 0 }
    return _runtime_bytes_get(data, 0)
}

function gowinffi_read_u16(pointer: integer, offset: integer) -> integer {
    if pointer == 0 then { return 0 }
    let data = _runtime_mem_read(pointer + offset, 2)
    if bytes.length(data) < 2 then { return 0 }
    let lo = _runtime_bytes_get(data, 0)
    let hi = _runtime_bytes_get(data, 1)
    return lo | (hi << 8)
}

function gowinffi_read_u32(pointer: integer, offset: integer) -> integer {
    if pointer == 0 then { return 0 }
    let data = _runtime_mem_read(pointer + offset, 4)
    if bytes.length(data) < 4 then { return 0 }
    let b0 = _runtime_bytes_get(data, 0)
    let b1 = _runtime_bytes_get(data, 1)
    let b2 = _runtime_bytes_get(data, 2)
    let b3 = _runtime_bytes_get(data, 3)
    return b0 | (b1 << 8) | (b2 << 16) | (b3 << 24)
}

function gowinffi_read_i32(pointer: integer, offset: integer) -> integer {
    let value = gowinffi_read_u32(pointer, offset)
    if value >= 2147483648 then {
        return value - 4294967296
    }
    return value
}

function gowinffi_read_u64(pointer: integer, offset: integer) -> integer {
    if pointer == 0 then { return 0 }
    let data = _runtime_mem_read(pointer + offset, 8)
    if bytes.length(data) < 8 then { return 0 }
    let mutable value = 0
    let mutable i = 7
    while i >= 0 {
        value = (value << 8) | _runtime_bytes_get(data, i)
        i -= 1
    }
    return value
}

function gowinffi_read_pointer(pointer: integer, offset: integer) -> integer {
    return gowinffi_read_u64(pointer, offset)
}

function gowinffi_write_u16(pointer: integer, offset: integer, value: integer) {
    if pointer == 0 then { return }
    let data = bytes.new(2)
    bytes.append(data, value & 255)
    bytes.append(data, (value >> 8) & 255)
    _runtime_mem_write(pointer + offset, data)
}

function gowinffi_write_u32(pointer: integer, offset: integer, value: integer) {
    if pointer == 0 then { return }
    let data = bytes.new(4)
    bytes.append(data, value & 255)
    bytes.append(data, (value >> 8) & 255)
    bytes.append(data, (value >> 16) & 255)
    bytes.append(data, (value >> 24) & 255)
    _runtime_mem_write(pointer + offset, data)
}

function gowinffi_write_u64(pointer: integer, offset: integer, value: integer) {
    if pointer == 0 then { return }
    let data = bytes.new(8)
    let mutable v = value
    let mutable i = 0
    while i < 8 {
        bytes.append(data, v & 255)
        v = v >> 8
        i += 1
    }
    _runtime_mem_write(pointer + offset, data)
}

function gowinffi_write_pointer(pointer: integer, offset: integer, value: integer) {
    gowinffi_write_u64(pointer, offset, value)
}

function gowinffi_write_filetime(pointer: integer, offset: integer, value: Filetime) {
    gowinffi_write_u32(pointer, offset, value.lowdatetime)
    gowinffi_write_u32(pointer, offset + 4, value.highdatetime)
}

function gowinffi_read_filetime(pointer: integer, offset: integer) -> Filetime {
    return Filetime(
        lowdatetime: gowinffi_read_u32(pointer, offset),
        highdatetime: gowinffi_read_u32(pointer, offset + 4))
}

function gowinffi_format_filetime(value: Filetime) {
    return value
}

function gowinffi_read_wstr(pointer: integer) -> string {
    if pointer == 0 then { return "" }
    return _runtime_mem_read_wstr(pointer)
}

function gowinffi_read_utf16(pointer: integer, units: integer) -> string {
    if pointer == 0 or units <= 0 then { return "" }
    let raw = _runtime_mem_read(pointer, units * 2)
    when utf8.utf16_le_decode(raw) is {
        Result.ok(value: text) => { return text }
        Result.error(problem: _) => { return "" }
    }
    return ""
}

function gowinffi_wide_z_length(pointer: integer) -> integer {
    if pointer == 0 then { return 0 }
    let mutable n = 0
    while n < 65536 {
        if gowinffi_read_u16(pointer, n * 2) == 0 then { return n }
        n += 1
    }
    return n
}

function gowinffi_read_cstr(pointer: integer) -> string {
    if pointer == 0 then { return "" }
    return _runtime_mem_read_cstr(pointer)
}

function gowinffi_read_cstr_fixed(pointer: integer, max_length: integer) -> string {
    if pointer == 0 or max_length <= 0 then { return "" }
    let data = _runtime_mem_read(pointer, max_length)
    let count = bytes.length(data)
    let mutable n = 0
    while n < count and _runtime_bytes_get(data, n) != 0 {
        n += 1
    }
    return utf8.to_valid_string(bytes.slice(data, 0, n))
}

function gowinffi_read_bytes(pointer: integer, length: integer) -> Bytes {
    if pointer == 0 or length <= 0 then { return bytes.new() }
    return _runtime_mem_read(pointer, length)
}

// ---- Win32 error mapping and FormatMessage ---------------------------------

function gowinffi_error_kind_for_code(code: integer) -> ErrorKind {
    if code == 2 or code == 3 or code == 18 or code == 53 or code == 1168 then {
        return ErrorKind.not_found
    }
    if code == 5 or code == 1314 or code == 10013 then {
        return ErrorKind.permission_denied
    }
    if code == 80 or code == 183 then {
        return ErrorKind.already_exists
    }
    if code == 6 or code == 13 or code == 87 or code == 122 or code == 123 then {
        return ErrorKind.invalid_input
    }
    if code == 38 or code == 109 or code == 232 or code == 995 or code == 997 then {
        return ErrorKind.io_failure
    }
    if code == 10004 then {
        return ErrorKind.interrupted
    }
    if code == 10035 then {
        return ErrorKind.would_block
    }
    if code == 1 or code == 50 or code == 120 or code == 10038 then {
        return ErrorKind.unsupported
    }
    return ErrorKind.other
}

function gowinffi_trim_error_text(text: string) -> string {
    let mutable end = text.length()
    while end > 0 {
        let ch = text[end - 1]
        if ch == '\n' or ch == '\r' then {
            end -= 1
        } else if ch == ' ' or ch == '\t' then {
            end -= 1
        } else {
            break
        }
    }
    if end == text.length() then { return text }
    return text[from 0 until end]
}

function gowinffi_format_message_with_language(flags: integer, msgsrc: integer, msgid: integer, langid: integer, args: integer) -> Result<string, Error> {
    let (load_status, lib) = _runtime_ffi_load("kernel32.dll")
    if load_status != 0 then {
        return Result.error(problem: gowinffi_win_error_code(load_status))
    }
    let (lookup_status, proc) = _runtime_ffi_lookup(lib, "FormatMessageW")
    if lookup_status != 0 then {
        return Result.error(problem: gowinffi_win_error_code(126))
    }
    let (free_status, local_free_proc) = _runtime_ffi_lookup(lib, "LocalFree")
    if free_status != 0 then {
        return Result.error(problem: gowinffi_win_error_code(126))
    }
    let use_allocate = (flags & 256) != 0
    if use_allocate then {
        let slot = _runtime_mem_alloc(8)
        gowinffi_write_u64(slot, 0, 0)
        let n = _runtime_ffi_call7(proc, flags, msgsrc, msgid, langid, slot, 0, args)
        if n == 0 then {
            let err = gowinffi_last_error_code()
            _runtime_mem_free(slot)
            return Result.error(problem: gowinffi_win_error_code(err))
        }
        let pointer = gowinffi_read_u64(slot, 0)
        let text = gowinffi_read_wstr(pointer)
        _runtime_ffi_call1(local_free_proc, pointer)
        _runtime_mem_free(slot)
        return Result.ok(value: gowinffi_trim_error_text(text))
    }
    let buffer = _runtime_mem_alloc(8192)
    let n = _runtime_ffi_call7(proc, flags, msgsrc, msgid, langid, buffer, 4096, args)
    if n == 0 then {
        let err = gowinffi_last_error_code()
        _runtime_mem_free(buffer)
        return Result.error(problem: gowinffi_win_error_code(err))
    }
    let text = gowinffi_read_wstr(buffer)
    _runtime_mem_free(buffer)
    return Result.ok(value: gowinffi_trim_error_text(text))
}

function gowinffi_win_error_code(code: integer) -> Error {
    let kind = gowinffi_error_kind_for_code(code)
    let mutable message = ""
    let flags = 4096 | 512 | 256
    when gowinffi_format_message_with_language(flags, 0, code, 1033, 0) is {
        Result.ok(value: text) => {
            if text.length() > 0 then { message = text }
        }
        Result.error(problem: _) => { }
    }
    if message.length() == 0 then {
        message = "windows error {code}"
    }
    return Error(kind: kind, message: message, code: code)
}

function gowinffi_format_message(flags: integer, msgsrc: integer, msgid: integer, langid: integer, buf: Bytes, args: integer) -> Result<string, Error> {
    let result = gowinffi_format_message_with_language(flags, msgsrc, msgid, langid, args)
    when result is {
        Result.ok(value: text) => {
            let encoded = utf8.utf16_le_encode(text)
            bytes.clear(buf)
            bytes.append_bytes(buf, encoded)
            return Result.ok(value: text)
        }
        Result.error(problem: e) => { return Result.error(problem: e) }
    }
    return Result.error(problem: gowinffi_win_error_code(87))
}

function gowinffi_local_free(hmem: integer) -> Result<integer, Error> {
    let (load_status, lib) = _runtime_ffi_load("kernel32.dll")
    if load_status != 0 then {
        return Result.error(problem: gowinffi_win_error_code(load_status))
    }
    let (lookup_status, proc) = _runtime_ffi_lookup(lib, "LocalFree")
    if lookup_status != 0 then {
        return Result.error(problem: gowinffi_win_error_code(126))
    }
    let remaining = _runtime_ffi_call1(proc, hmem)
    if remaining != 0 then {
        return Result.error(problem: gowinffi_win_error_code(remaining))
    }
    return Result.ok(value: remaining)
}

// ---- library/procedure lookup ----------------------------------------------

function gowinffi_load_library_raw(lib: string) -> Result<integer, Error> {
    let (status, handle) = _runtime_ffi_load(lib)
    if status == 0 then { return Result.ok(value: handle) }
    let mutable code = gowinffi_last_error_code()
    if code != 0 then {
        return Result.error(problem: gowinffi_win_error_code(code))
    }
    return Result.error(problem: errors.from_runtime(status, handle))
}

function gowinffi_library_in_state(mutable state: GowinFfiState, lib: string) -> Result<integer, Error> {
    let normalized = strings.to_lower(lib)
    if normalized == "kernel32.dll" or normalized == "kernel32" then {
        if state.kernel32 == 0 then {
            when gowinffi_load_library_raw("kernel32.dll") is {
                Result.ok(value: handle) => { state.kernel32 = handle }
                Result.error(problem: e) => { return Result.error(problem: e) }
            }
        }
        return Result.ok(value: state.kernel32)
    }
    if normalized == "ws2_32.dll" or normalized == "ws2_32" then {
        if state.ws2_32 == 0 then {
            when gowinffi_load_library_raw("ws2_32.dll") is {
                Result.ok(value: handle) => { state.ws2_32 = handle }
                Result.error(problem: e) => { return Result.error(problem: e) }
            }
        }
        return Result.ok(value: state.ws2_32)
    }
    if normalized == "mswsock.dll" or normalized == "mswsock" then {
        if state.mswsock == 0 then {
            when gowinffi_load_library_raw("mswsock.dll") is {
                Result.ok(value: handle) => { state.mswsock = handle }
                Result.error(problem: e) => { return Result.error(problem: e) }
            }
        }
        return Result.ok(value: state.mswsock)
    }
    if normalized == "iphlpapi.dll" or normalized == "iphlpapi" then {
        if state.iphlpapi == 0 then {
            when gowinffi_load_library_raw("iphlpapi.dll") is {
                Result.ok(value: handle) => { state.iphlpapi = handle }
                Result.error(problem: e) => { return Result.error(problem: e) }
            }
        }
        return Result.ok(value: state.iphlpapi)
    }
    if normalized == "crypt32.dll" or normalized == "crypt32" then {
        if state.crypt32 == 0 then {
            when gowinffi_load_library_raw("crypt32.dll") is {
                Result.ok(value: handle) => { state.crypt32 = handle }
                Result.error(problem: e) => { return Result.error(problem: e) }
            }
        }
        return Result.ok(value: state.crypt32)
    }
    if normalized == "advapi32.dll" or normalized == "advapi32" then {
        if state.advapi32 == 0 then {
            when gowinffi_load_library_raw("advapi32.dll") is {
                Result.ok(value: handle) => { state.advapi32 = handle }
                Result.error(problem: e) => { return Result.error(problem: e) }
            }
        }
        return Result.ok(value: state.advapi32)
    }
    if normalized == "netapi32.dll" or normalized == "netapi32" then {
        if state.netapi32 == 0 then {
            when gowinffi_load_library_raw("netapi32.dll") is {
                Result.ok(value: handle) => { state.netapi32 = handle }
                Result.error(problem: e) => { return Result.error(problem: e) }
            }
        }
        return Result.ok(value: state.netapi32)
    }
    if normalized == "dnsapi.dll" or normalized == "dnsapi" then {
        if state.dnsapi == 0 then {
            when gowinffi_load_library_raw("dnsapi.dll") is {
                Result.ok(value: handle) => { state.dnsapi = handle }
                Result.error(problem: e) => { return Result.error(problem: e) }
            }
        }
        return Result.ok(value: state.dnsapi)
    }
    if normalized == "userenv.dll" or normalized == "userenv" then {
        if state.userenv == 0 then {
            when gowinffi_load_library_raw("userenv.dll") is {
                Result.ok(value: handle) => { state.userenv = handle }
                Result.error(problem: e) => { return Result.error(problem: e) }
            }
        }
        return Result.ok(value: state.userenv)
    }
    if normalized == "shell32.dll" or normalized == "shell32" then {
        if state.shell32 == 0 then {
            when gowinffi_load_library_raw("shell32.dll") is {
                Result.ok(value: handle) => { state.shell32 = handle }
                Result.error(problem: e) => { return Result.error(problem: e) }
            }
        }
        return Result.ok(value: state.shell32)
    }
    return gowinffi_load_library_raw(lib)
}

function gowinffi_state_increment_calls(mutable state: GowinFfiState) {
    state.call_count += 1
}

function gowinffi_state_set_cancel_io_ex(mutable state: GowinFfiState, value: integer) {
    state.cancel_io_ex = value
}

function gowinffi_state_set_set_file_completion(mutable state: GowinFfiState, value: integer) {
    state.set_file_completion = value
}

function gowinffi_state_set_create_symbolic_link(mutable state: GowinFfiState, value: integer) {
    state.create_symbolic_link = value
}

function gowinffi_state_set_get_addr_info(mutable state: GowinFfiState, value: integer) {
    state.get_addr_info = value
}

function gowinffi_state_set_connect_ex(mutable state: GowinFfiState, value: integer) {
    state.connect_ex = value
}

function gowinffi_library(lib: string) -> Result<integer, Error> {
    return gowinffi_library_in_state(GOWINFFI_STATE, lib)
}

function gowinffi_api(lib: string, name: string) -> Result<integer, Error> {
    let library = gowinffi_library(lib)
    let mutable handle = 0
    when library is {
        Result.ok(value: value) => { handle = value }
        Result.error(problem: e) => { return Result.error(problem: e) }
    }
    let (status, payload) = _runtime_ffi_lookup(handle, name)
    if status == 0 then { return Result.ok(value: payload) }
    let mutable code = gowinffi_last_error_code()
    if code == 0 then { code = 127 }
    return Result.error(problem: gowinffi_win_error_code(code))
}

// ---- raw procedure calls (0..18 integer/pointer arguments) -----------------

function gowinffi_arg(args: [integer], index: integer) -> integer {
    if index < args.length() then { return args[index] }
    return 0
}

naked function gowinffi_raw_call9(target: integer, a1: integer, a2: integer, a3: integer, a4: integer, a5: integer, a6: integer, a7: integer, a8: integer, a9: integer) -> integer {
    naked_asm(`movq %rcx, %r10
    movq %rdx, %rcx
    movq %r8, %rdx
    movq %r9, %r8
    movq 40(%rsp), %r9
    subq $72, %rsp
    movq 120(%rsp), %rax
    movq %rax, 32(%rsp)
    movq 128(%rsp), %rax
    movq %rax, 40(%rsp)
    movq 136(%rsp), %rax
    movq %rax, 48(%rsp)
    movq 144(%rsp), %rax
    movq %rax, 56(%rsp)
    movq 152(%rsp), %rax
    movq %rax, 64(%rsp)
    call *%r10
    movq %rdx, gowinffi_last_r2(%rip)
    addq $72, %rsp
    ret`)
}

naked function gowinffi_raw_call10(target: integer, a1: integer, a2: integer, a3: integer, a4: integer, a5: integer, a6: integer, a7: integer, a8: integer, a9: integer, a10: integer) -> integer {
    naked_asm(`movq %rcx, %r10
    movq %rdx, %rcx
    movq %r8, %rdx
    movq %r9, %r8
    movq 40(%rsp), %r9
    subq $88, %rsp
    movq 136(%rsp), %rax
    movq %rax, 32(%rsp)
    movq 144(%rsp), %rax
    movq %rax, 40(%rsp)
    movq 152(%rsp), %rax
    movq %rax, 48(%rsp)
    movq 160(%rsp), %rax
    movq %rax, 56(%rsp)
    movq 168(%rsp), %rax
    movq %rax, 64(%rsp)
    movq 176(%rsp), %rax
    movq %rax, 72(%rsp)
    call *%r10
    movq %rdx, gowinffi_last_r2(%rip)
    addq $88, %rsp
    ret`)
}

naked function gowinffi_raw_call12(target: integer, a1: integer, a2: integer, a3: integer, a4: integer, a5: integer, a6: integer, a7: integer, a8: integer, a9: integer, a10: integer, a11: integer, a12: integer) -> integer {
    naked_asm(`movq %rcx, %r10
    movq %rdx, %rcx
    movq %r8, %rdx
    movq %r9, %r8
    movq 40(%rsp), %r9
    subq $104, %rsp
    movq 152(%rsp), %rax
    movq %rax, 32(%rsp)
    movq 160(%rsp), %rax
    movq %rax, 40(%rsp)
    movq 168(%rsp), %rax
    movq %rax, 48(%rsp)
    movq 176(%rsp), %rax
    movq %rax, 56(%rsp)
    movq 184(%rsp), %rax
    movq %rax, 64(%rsp)
    movq 192(%rsp), %rax
    movq %rax, 72(%rsp)
    movq 200(%rsp), %rax
    movq %rax, 80(%rsp)
    movq 208(%rsp), %rax
    movq %rax, 88(%rsp)
    call *%r10
    movq %rdx, gowinffi_last_r2(%rip)
    addq $104, %rsp
    ret`)
}

naked function gowinffi_raw_call15(target: integer, a1: integer, a2: integer, a3: integer, a4: integer, a5: integer, a6: integer, a7: integer, a8: integer, a9: integer, a10: integer, a11: integer, a12: integer, a13: integer, a14: integer, a15: integer) -> integer {
    naked_asm(`movq %rcx, %r10
    movq %rdx, %rcx
    movq %r8, %rdx
    movq %r9, %r8
    movq 40(%rsp), %r9
    subq $120, %rsp
    movq 168(%rsp), %rax
    movq %rax, 32(%rsp)
    movq 176(%rsp), %rax
    movq %rax, 40(%rsp)
    movq 184(%rsp), %rax
    movq %rax, 48(%rsp)
    movq 192(%rsp), %rax
    movq %rax, 56(%rsp)
    movq 200(%rsp), %rax
    movq %rax, 64(%rsp)
    movq 208(%rsp), %rax
    movq %rax, 72(%rsp)
    movq 216(%rsp), %rax
    movq %rax, 80(%rsp)
    movq 224(%rsp), %rax
    movq %rax, 88(%rsp)
    movq 232(%rsp), %rax
    movq %rax, 96(%rsp)
    movq 240(%rsp), %rax
    movq %rax, 104(%rsp)
    movq 248(%rsp), %rax
    movq %rax, 112(%rsp)
    call *%r10
    movq %rdx, gowinffi_last_r2(%rip)
    addq $120, %rsp
    ret`)
}

naked function gowinffi_raw_call18(target: integer, a1: integer, a2: integer, a3: integer, a4: integer, a5: integer, a6: integer, a7: integer, a8: integer, a9: integer, a10: integer, a11: integer, a12: integer, a13: integer, a14: integer, a15: integer, a16: integer, a17: integer, a18: integer) -> integer {
    naked_asm(`movq %rcx, %r10
    movq %rdx, %rcx
    movq %r8, %rdx
    movq %r9, %r8
    movq 40(%rsp), %r9
    subq $152, %rsp
    movq 200(%rsp), %rax
    movq %rax, 32(%rsp)
    movq 208(%rsp), %rax
    movq %rax, 40(%rsp)
    movq 216(%rsp), %rax
    movq %rax, 48(%rsp)
    movq 224(%rsp), %rax
    movq %rax, 56(%rsp)
    movq 232(%rsp), %rax
    movq %rax, 64(%rsp)
    movq 240(%rsp), %rax
    movq %rax, 72(%rsp)
    movq 248(%rsp), %rax
    movq %rax, 80(%rsp)
    movq 256(%rsp), %rax
    movq %rax, 88(%rsp)
    movq 264(%rsp), %rax
    movq %rax, 96(%rsp)
    movq 272(%rsp), %rax
    movq %rax, 104(%rsp)
    movq 280(%rsp), %rax
    movq %rax, 112(%rsp)
    movq 288(%rsp), %rax
    movq %rax, 120(%rsp)
    movq 296(%rsp), %rax
    movq %rax, 128(%rsp)
    movq 304(%rsp), %rax
    movq %rax, 136(%rsp)
    call *%r10
    movq %rdx, gowinffi_last_r2(%rip)
    addq $152, %rsp
    ret`)
}

function gowinffi_read_last_r2() -> integer {
    let mutable value = 0
    asm(`movq gowinffi_last_r2(%%rip), %0`, outputs: [["=r", value]])
    return value
}

function gowinffi_call_raw(address: integer, args: [integer]) -> GowinCallResult {
    let n = args.length()
    if n > 18 then {
        return GowinCallResult(r1: 0, r2: 0, errno: 87)
    }
    let mutable r1 = 0
    if n <= 9 then {
        r1 = gowinffi_raw_call9(address,
            gowinffi_arg(args, 0), gowinffi_arg(args, 1), gowinffi_arg(args, 2),
            gowinffi_arg(args, 3), gowinffi_arg(args, 4), gowinffi_arg(args, 5),
            gowinffi_arg(args, 6), gowinffi_arg(args, 7), gowinffi_arg(args, 8))
    } else if n <= 10 then {
        r1 = gowinffi_raw_call10(address,
            gowinffi_arg(args, 0), gowinffi_arg(args, 1), gowinffi_arg(args, 2),
            gowinffi_arg(args, 3), gowinffi_arg(args, 4), gowinffi_arg(args, 5),
            gowinffi_arg(args, 6), gowinffi_arg(args, 7), gowinffi_arg(args, 8),
            gowinffi_arg(args, 9))
    } else if n <= 12 then {
        r1 = gowinffi_raw_call12(address,
            gowinffi_arg(args, 0), gowinffi_arg(args, 1), gowinffi_arg(args, 2),
            gowinffi_arg(args, 3), gowinffi_arg(args, 4), gowinffi_arg(args, 5),
            gowinffi_arg(args, 6), gowinffi_arg(args, 7), gowinffi_arg(args, 8),
            gowinffi_arg(args, 9), gowinffi_arg(args, 10), gowinffi_arg(args, 11))
    } else if n <= 15 then {
        r1 = gowinffi_raw_call15(address,
            gowinffi_arg(args, 0), gowinffi_arg(args, 1), gowinffi_arg(args, 2),
            gowinffi_arg(args, 3), gowinffi_arg(args, 4), gowinffi_arg(args, 5),
            gowinffi_arg(args, 6), gowinffi_arg(args, 7), gowinffi_arg(args, 8),
            gowinffi_arg(args, 9), gowinffi_arg(args, 10), gowinffi_arg(args, 11),
            gowinffi_arg(args, 12), gowinffi_arg(args, 13), gowinffi_arg(args, 14))
    } else {
        r1 = gowinffi_raw_call18(address,
            gowinffi_arg(args, 0), gowinffi_arg(args, 1), gowinffi_arg(args, 2),
            gowinffi_arg(args, 3), gowinffi_arg(args, 4), gowinffi_arg(args, 5),
            gowinffi_arg(args, 6), gowinffi_arg(args, 7), gowinffi_arg(args, 8),
            gowinffi_arg(args, 9), gowinffi_arg(args, 10), gowinffi_arg(args, 11),
            gowinffi_arg(args, 12), gowinffi_arg(args, 13), gowinffi_arg(args, 14),
            gowinffi_arg(args, 15), gowinffi_arg(args, 16), gowinffi_arg(args, 17))
    }
    let second = gowinffi_read_last_r2()
    let err = _runtime_win_get_last_error()
    gowinffi_state_increment_calls(GOWINFFI_STATE)
    return GowinCallResult(r1: r1, r2: second, errno: err)
}

function gowinffi_call_address(address: integer, args: [integer]) -> integer {
    if address == 0 then { return 0 }
    return gowinffi_call_raw(address, args).r1
}

function gowinffi_call_api(lib: string, name: string, args: [integer]) -> Result<integer, Error> {
    let found = gowinffi_api(lib, name)
    when found is {
        Result.ok(value: address) => {
            return Result.ok(value: gowinffi_call_address(address, args))
        }
        Result.error(problem: e) => { return Result.error(problem: e) }
    }
    return Result.error(problem: gowinffi_win_error_code(127))
}

function gowinffi_call_api_result(lib: string, name: string, args: [integer]) -> Result<GowinCallResult, Error> {
    let found = gowinffi_api(lib, name)
    when found is {
        Result.ok(value: address) => {
            return Result.ok(value: gowinffi_call_raw(address, args))
        }
        Result.error(problem: e) => { return Result.error(problem: e) }
    }
    return Result.error(problem: gowinffi_win_error_code(127))
}

// Convert a raw Win32 call result into a unit Result (failure when r1 == 0).
function gowinffi_check_bool(result: GowinCallResult) -> Result<unit, Error> {
    if result.r1 != 0 then { return Result.ok(value: ()) }
    let mutable code = result.errno
    if code == 0 then { code = 1 }
    return Result.error(problem: gowinffi_win_error_code(code))
}

// Convert a raw Win32 call result into a value only on r1 != 0.
function gowinffi_check_bool_value(result: GowinCallResult) -> Result<integer, Error> {
    if result.r1 != 0 then { return Result.ok(value: result.r1) }
    let mutable code = result.errno
    if code == 0 then { code = 1 }
    return Result.error(problem: gowinffi_win_error_code(code))
}

function gowinffi_last_error_code() -> integer {
    return _runtime_win_get_last_error()
}

function gowinffi_last_error() -> Result<unit, Error> {
    let mutable code = _runtime_win_get_last_error()
    if code == 0 then { return Result.ok(value: ()) }
    return Result.error(problem: gowinffi_win_error_code(code))
}

function gowinffi_set_last_error(code: integer) {
    _runtime_win_set_last_error(code)
}

// ---- Go syscall Syscall* / Proc.Call wrappers ------------------------------

function gowinffi_syscall_n(address: integer, args: [integer]) -> GowinCallResult {
    return gowinffi_call_raw(address, args)
}

function gowinffi_syscall(trap: integer, nargs: integer, a1: integer, a2: integer, a3: integer) -> GowinCallResult {
    let mutable args: [integer] = []
    if nargs >= 1 then { args.push(a1) }
    if nargs >= 2 then { args.push(a2) }
    if nargs >= 3 then { args.push(a3) }
    return gowinffi_call_raw(trap, args)
}

function gowinffi_syscall6(trap: integer, nargs: integer, a1: integer, a2: integer, a3: integer, a4: integer, a5: integer, a6: integer) -> GowinCallResult {
    let mutable args: [integer] = []
    if nargs >= 1 then { args.push(a1) }
    if nargs >= 2 then { args.push(a2) }
    if nargs >= 3 then { args.push(a3) }
    if nargs >= 4 then { args.push(a4) }
    if nargs >= 5 then { args.push(a5) }
    if nargs >= 6 then { args.push(a6) }
    return gowinffi_call_raw(trap, args)
}

function gowinffi_syscall9(trap: integer, nargs: integer, a1: integer, a2: integer, a3: integer, a4: integer, a5: integer, a6: integer, a7: integer, a8: integer, a9: integer) -> GowinCallResult {
    let mutable args: [integer] = []
    if nargs >= 1 then { args.push(a1) }
    if nargs >= 2 then { args.push(a2) }
    if nargs >= 3 then { args.push(a3) }
    if nargs >= 4 then { args.push(a4) }
    if nargs >= 5 then { args.push(a5) }
    if nargs >= 6 then { args.push(a6) }
    if nargs >= 7 then { args.push(a7) }
    if nargs >= 8 then { args.push(a8) }
    if nargs >= 9 then { args.push(a9) }
    return gowinffi_call_raw(trap, args)
}

function gowinffi_syscall12(trap: integer, nargs: integer, a1: integer, a2: integer, a3: integer, a4: integer, a5: integer, a6: integer, a7: integer, a8: integer, a9: integer, a10: integer, a11: integer, a12: integer) -> GowinCallResult {
    let mutable args: [integer] = []
    if nargs >= 1 then { args.push(a1) }
    if nargs >= 2 then { args.push(a2) }
    if nargs >= 3 then { args.push(a3) }
    if nargs >= 4 then { args.push(a4) }
    if nargs >= 5 then { args.push(a5) }
    if nargs >= 6 then { args.push(a6) }
    if nargs >= 7 then { args.push(a7) }
    if nargs >= 8 then { args.push(a8) }
    if nargs >= 9 then { args.push(a9) }
    if nargs >= 10 then { args.push(a10) }
    if nargs >= 11 then { args.push(a11) }
    if nargs >= 12 then { args.push(a12) }
    return gowinffi_call_raw(trap, args)
}

function gowinffi_syscall15(trap: integer, nargs: integer, a1: integer, a2: integer, a3: integer, a4: integer, a5: integer, a6: integer, a7: integer, a8: integer, a9: integer, a10: integer, a11: integer, a12: integer, a13: integer, a14: integer, a15: integer) -> GowinCallResult {
    let mutable args: [integer] = []
    if nargs >= 1 then { args.push(a1) }
    if nargs >= 2 then { args.push(a2) }
    if nargs >= 3 then { args.push(a3) }
    if nargs >= 4 then { args.push(a4) }
    if nargs >= 5 then { args.push(a5) }
    if nargs >= 6 then { args.push(a6) }
    if nargs >= 7 then { args.push(a7) }
    if nargs >= 8 then { args.push(a8) }
    if nargs >= 9 then { args.push(a9) }
    if nargs >= 10 then { args.push(a10) }
    if nargs >= 11 then { args.push(a11) }
    if nargs >= 12 then { args.push(a12) }
    if nargs >= 13 then { args.push(a13) }
    if nargs >= 14 then { args.push(a14) }
    if nargs >= 15 then { args.push(a15) }
    return gowinffi_call_raw(trap, args)
}

function gowinffi_syscall18(trap: integer, nargs: integer, a1: integer, a2: integer, a3: integer, a4: integer, a5: integer, a6: integer, a7: integer, a8: integer, a9: integer, a10: integer, a11: integer, a12: integer, a13: integer, a14: integer, a15: integer, a16: integer, a17: integer, a18: integer) -> GowinCallResult {
    let mutable args: [integer] = []
    if nargs >= 1 then { args.push(a1) }
    if nargs >= 2 then { args.push(a2) }
    if nargs >= 3 then { args.push(a3) }
    if nargs >= 4 then { args.push(a4) }
    if nargs >= 5 then { args.push(a5) }
    if nargs >= 6 then { args.push(a6) }
    if nargs >= 7 then { args.push(a7) }
    if nargs >= 8 then { args.push(a8) }
    if nargs >= 9 then { args.push(a9) }
    if nargs >= 10 then { args.push(a10) }
    if nargs >= 11 then { args.push(a11) }
    if nargs >= 12 then { args.push(a12) }
    if nargs >= 13 then { args.push(a13) }
    if nargs >= 14 then { args.push(a14) }
    if nargs >= 15 then { args.push(a15) }
    if nargs >= 16 then { args.push(a16) }
    if nargs >= 17 then { args.push(a17) }
    if nargs >= 18 then { args.push(a18) }
    return gowinffi_call_raw(trap, args)
}

function gowinffi_proc_call(proc: Proc, args: [integer]) -> GowinCallResult {
    if proc.dll == 0 then {
        return GowinCallResult(r1: 0, r2: 0, errno: 6)
    }
    let (status, address) = _runtime_ffi_lookup(proc.dll, proc.name)
    if status != 0 then {
        let mutable code = gowinffi_last_error_code()
        if code == 0 then { code = 127 }
        return GowinCallResult(r1: 0, r2: 0, errno: code)
    }
    return gowinffi_call_raw(address, args)
}

function gowinffi_lazy_proc_addr(mutable proc: LazyProc) -> Result<integer, Error> {
    if proc.resolved and proc.address != 0 then {
        return Result.ok(value: proc.address)
    }
    let mutable handle = proc.handle
    if handle == 0 then {
        when gowinffi_load_library_raw(proc.dll_name) is {
            Result.ok(value: loaded) => {
                handle = loaded
                proc.handle = loaded
            }
            Result.error(problem: e) => { return Result.error(problem: e) }
        }
    }
    let (status, address) = _runtime_ffi_lookup(handle, proc.name)
    if status != 0 then {
        let mutable code = gowinffi_last_error_code()
        if code == 0 then { code = 127 }
        return Result.error(problem: gowinffi_win_error_code(code))
    }
    proc.address = address
    proc.resolved = true
    return Result.ok(value: address)
}

function gowinffi_lazy_proc_call(mutable proc: LazyProc, args: [integer]) -> GowinCallResult {
    let resolved = gowinffi_lazy_proc_addr(proc)
    when resolved is {
        Result.ok(value: address) => { return gowinffi_call_raw(address, args) }
        Result.error(problem: e) => {
            return GowinCallResult(r1: 0, r2: 0, errno: e.code)
        }
    }
    return GowinCallResult(r1: 0, r2: 0, errno: 127)
}

// ---- callbacks -------------------------------------------------------------

function gowinffi_new_callback_arity<T>(fn: T, argument_count: integer) -> Result<integer, Error> {
    let (status, payload) = _runtime_ffi_callback(fn, argument_count)
    if status == 0 then { return Result.ok(value: payload) }
    return Result.error(problem: errors.from_runtime(status, payload))
}

function gowinffi_new_callback(fn: function(integer, integer, integer, integer) -> integer) -> Result<integer, Error> {
    return gowinffi_new_callback_arity(fn, 4)
}

function gowinffi_new_callback_cdecl(fn: function(integer, integer, integer, integer) -> integer) -> Result<integer, Error> {
    return gowinffi_new_callback_arity(fn, 4)
}

function gowinffi_callback_release(address: integer) -> Result<unit, Error> {
    let (status, payload) = _runtime_ffi_callback_release(address)
    if status == 0 then { return Result.ok(value: payload) }
    return Result.error(problem: errors.from_runtime(status, payload))
}

// ---- lazy optional Win32 entry points --------------------------------------

function gowinffi_load_cancel_io_ex() -> Result<unit, Error> {
    if GOWINFFI_STATE.cancel_io_ex != 0 then { return Result.ok(value: ()) }
    when gowinffi_api("kernel32.dll", "CancelIoEx") is {
        Result.ok(value: address) => {
            gowinffi_state_set_cancel_io_ex(GOWINFFI_STATE, address)
            return Result.ok(value: ())
        }
        Result.error(problem: e) => { return Result.error(problem: e) }
    }
    return Result.error(problem: gowinffi_win_error_code(127))
}

function gowinffi_cancel_io_ex_address() -> integer {
    return GOWINFFI_STATE.cancel_io_ex
}

function gowinffi_load_set_file_completion_notification_modes() -> Result<unit, Error> {
    if GOWINFFI_STATE.set_file_completion != 0 then { return Result.ok(value: ()) }
    when gowinffi_api("kernel32.dll", "SetFileCompletionNotificationModes") is {
        Result.ok(value: address) => {
            gowinffi_state_set_set_file_completion(GOWINFFI_STATE, address)
            return Result.ok(value: ())
        }
        Result.error(problem: e) => { return Result.error(problem: e) }
    }
    return Result.error(problem: gowinffi_win_error_code(127))
}

function gowinffi_set_file_completion_address() -> integer {
    return GOWINFFI_STATE.set_file_completion
}

function gowinffi_load_create_symbolic_link() -> Result<unit, Error> {
    if GOWINFFI_STATE.create_symbolic_link != 0 then { return Result.ok(value: ()) }
    when gowinffi_api("kernel32.dll", "CreateSymbolicLinkW") is {
        Result.ok(value: address) => {
            gowinffi_state_set_create_symbolic_link(GOWINFFI_STATE, address)
            return Result.ok(value: ())
        }
        Result.error(problem: e) => { return Result.error(problem: e) }
    }
    return Result.error(problem: gowinffi_win_error_code(127))
}

function gowinffi_create_symbolic_link_address() -> integer {
    return GOWINFFI_STATE.create_symbolic_link
}

function gowinffi_load_get_addr_info() -> Result<unit, Error> {
    if GOWINFFI_STATE.get_addr_info != 0 then { return Result.ok(value: ()) }
    when gowinffi_api("ws2_32.dll", "GetAddrInfoW") is {
        Result.ok(value: address) => {
            gowinffi_state_set_get_addr_info(GOWINFFI_STATE, address)
            return Result.ok(value: ())
        }
        Result.error(problem: e) => { return Result.error(problem: e) }
    }
    return Result.error(problem: gowinffi_win_error_code(127))
}

function gowinffi_get_addr_info_address() -> integer {
    return GOWINFFI_STATE.get_addr_info
}

function gowinffi_connect_ex_guid_bytes() -> Bytes {
    let data = bytes.new(16)
    bytes.append(data, 185)
    bytes.append(data, 7)
    bytes.append(data, 162)
    bytes.append(data, 37)
    bytes.append(data, 243)
    bytes.append(data, 221)
    bytes.append(data, 96)
    bytes.append(data, 70)
    bytes.append(data, 142)
    bytes.append(data, 233)
    bytes.append(data, 118)
    bytes.append(data, 229)
    bytes.append(data, 140)
    bytes.append(data, 116)
    bytes.append(data, 6)
    bytes.append(data, 62)
    return data
}

function gowinffi_load_connect_ex() -> Result<unit, Error> {
    if GOWINFFI_STATE.connect_ex != 0 then { return Result.ok(value: ()) }
    let startup = gowinffi_api("ws2_32.dll", "WSAStartup")
    let mutable startup_proc = 0
    when startup is {
        Result.ok(value: address) => { startup_proc = address }
        Result.error(problem: e) => { return Result.error(problem: e) }
    }
    let wsadata = _runtime_mem_alloc(512)
    let startup_result = gowinffi_call_raw(startup_proc, [516, wsadata])
    _runtime_mem_free(wsadata)
    if startup_result.r1 != 0 then {
        return Result.error(problem: gowinffi_win_error_code(startup_result.r1))
    }
    let socket_proc_r = gowinffi_api("ws2_32.dll", "socket")
    let mutable socket_proc = 0
    when socket_proc_r is {
        Result.ok(value: address) => { socket_proc = address }
        Result.error(problem: e) => { return Result.error(problem: e) }
    }
    let socket_result = gowinffi_call_raw(socket_proc, [2, 1, 6])
    let sock = socket_result.r1
    if sock == -1 or sock == 0 then {
        return Result.error(problem: gowinffi_win_error_code(socket_result.errno))
    }
    let mutable ioctl_proc = 0
    when gowinffi_api("ws2_32.dll", "WSAIoctl") is {
        Result.ok(value: address) => { ioctl_proc = address }
        Result.error(problem: e) => {
            when gowinffi_api("ws2_32.dll", "closesocket") is {
                Result.ok(value: close_proc) => { gowinffi_call_raw(close_proc, [sock]) }
                Result.error(problem: _) => { }
            }
            return Result.error(problem: e)
        }
    }
    let guid_ptr = _runtime_mem_alloc(16)
    let out_ptr = _runtime_mem_alloc(8)
    let returned_ptr = _runtime_mem_alloc(4)
    _runtime_mem_write(guid_ptr, gowinffi_connect_ex_guid_bytes())
    let ioctl_result = gowinffi_call_raw(ioctl_proc, [sock, 3355443206, guid_ptr, 16, out_ptr, 8, returned_ptr, 0, 0])
    let address = gowinffi_read_u64(out_ptr, 0)
    let err = ioctl_result.errno
    _runtime_mem_free(guid_ptr)
    _runtime_mem_free(out_ptr)
    _runtime_mem_free(returned_ptr)
    when gowinffi_api("ws2_32.dll", "closesocket") is {
        Result.ok(value: close_proc) => { gowinffi_call_raw(close_proc, [sock]) }
        Result.error(problem: _) => { }
    }
    when gowinffi_api("ws2_32.dll", "WSACleanup") is {
        Result.ok(value: cleanup_proc) => { gowinffi_call_raw(cleanup_proc, []) }
        Result.error(problem: _) => { }
    }
    if ioctl_result.r1 != 0 then {
        return Result.error(problem: gowinffi_win_error_code(err))
    }
    if address == 0 then {
        return Result.error(problem: gowinffi_win_error_code(1))
    }
    gowinffi_state_set_connect_ex(GOWINFFI_STATE, address)
    return Result.ok(value: ())
}

function gowinffi_connect_ex_address() -> integer {
    return GOWINFFI_STATE.connect_ex
}

// ---- misc shared Win32 helpers ---------------------------------------------

function gowinffi_alloc_utf8(text: string) -> integer {
    return gowinffi_alloc_cstr(text)
}

function gowinffi_read_utf8(pointer: integer, max_length: integer) -> string {
    if pointer == 0 then { return "" }
    let mutable result = ""
    let (status, payload) = _runtime_ffi_read_utf8(pointer, max_length)
    if status == 0 then { result = payload }
    return result
}

function gowinffi_read_wide(pointer: integer, max_chars: integer) -> string {
    if pointer == 0 then { return "" }
    let mutable result = ""
    let (status, payload) = _runtime_ffi_read_wide(pointer, max_chars)
    if status == 0 then { result = payload }
    return result
}
