// X standard library compatibility layer: dynamic library FFI (module winffi)
//
// Cross-platform dynamic library loading and raw function-pointer calls using
// integer/pointer arguments (up to 18 arguments) plus native memory helpers
// for structures and UTF-8/UTF-16 strings.  On Windows this wraps LoadLibraryW
// / GetProcAddress / FreeLibrary and the Win32 x64 calling convention; on
// POSIX it wraps dlopen / dlsym / dlclose.  Kernel-callback pointers returned
// by winffi_callback can be passed to APIs such as NewCallback-style hooks.
//
// The whole standard library funnels its FFI and native-memory traffic
// through this module so that the compiler only needs the minimal canonical
// `_runtime_ffi_*` (load/lookup/close/call/callback) and `_runtime_mem_*`
// (alloc/free/read/write) primitives; UTF-16 conversion, C/wchar string
// helpers and typed little-endian accessors below are pure X implementations
// layered on those four memory primitives.

module winffi

import bytes
import errors
import utf8

function winffi_load(path: string) -> Result<integer, Error> {
    let (status, payload) = _runtime_ffi_load(path)
    if status == 0 then { return Result.ok(value: payload) }
    return Result.error(problem: errors.from_runtime(status, payload))
}

function winffi_load_current() -> Result<integer, Error> {
    return winffi_load("")
}

function winffi_lookup(handle: integer, name: string) -> Result<integer, Error> {
    let (status, payload) = _runtime_ffi_lookup(handle, name)
    if status == 0 then { return Result.ok(value: payload) }
    return Result.error(problem: errors.from_runtime(status, payload))
}

function winffi_lookup_ordinal(handle: integer, ordinal: integer) -> Result<integer, Error> {
    let (status, payload) = _runtime_ffi_lookup_ordinal(handle, ordinal)
    if status == 0 then { return Result.ok(value: payload) }
    return Result.error(problem: errors.from_runtime(status, payload))
}

function winffi_close(handle: integer) -> Result<unit, Error> {
    let (status, payload) = _runtime_ffi_close(handle)
    if status == 0 then { return Result.ok(value: payload) }
    return Result.error(problem: errors.from_runtime(status, payload))
}

function winffi_call0(address: integer) -> integer { return _runtime_ffi_call0(address) }
function winffi_call1(address: integer, a1: integer) -> integer { return _runtime_ffi_call1(address, a1) }
function winffi_call2(address: integer, a1: integer, a2: integer) -> integer { return _runtime_ffi_call2(address, a1, a2) }
function winffi_call3(address: integer, a1: integer, a2: integer, a3: integer) -> integer { return _runtime_ffi_call3(address, a1, a2, a3) }
function winffi_call4(address: integer, a1: integer, a2: integer, a3: integer, a4: integer) -> integer { return _runtime_ffi_call4(address, a1, a2, a3, a4) }
function winffi_call5(address: integer, a1: integer, a2: integer, a3: integer, a4: integer, a5: integer) -> integer { return _runtime_ffi_call5(address, a1, a2, a3, a4, a5) }
function winffi_call6(address: integer, a1: integer, a2: integer, a3: integer, a4: integer, a5: integer, a6: integer) -> integer { return _runtime_ffi_call6(address, a1, a2, a3, a4, a5, a6) }
function winffi_call7(address: integer, a1: integer, a2: integer, a3: integer, a4: integer, a5: integer, a6: integer, a7: integer) -> integer { return _runtime_ffi_call7(address, a1, a2, a3, a4, a5, a6, a7) }
function winffi_call8(address: integer, a1: integer, a2: integer, a3: integer, a4: integer, a5: integer, a6: integer, a7: integer, a8: integer) -> integer { return _runtime_ffi_call8(address, a1, a2, a3, a4, a5, a6, a7, a8) }
function winffi_call9(address: integer, a1: integer, a2: integer, a3: integer, a4: integer, a5: integer, a6: integer, a7: integer, a8: integer, a9: integer) -> integer { return _runtime_native_ffi_call9(address, a1, a2, a3, a4, a5, a6, a7, a8, a9) }
function winffi_call10(address: integer, a1: integer, a2: integer, a3: integer, a4: integer, a5: integer, a6: integer, a7: integer, a8: integer, a9: integer, a10: integer) -> integer { return _runtime_native_ffi_call10(address, a1, a2, a3, a4, a5, a6, a7, a8, a9, a10) }
function winffi_call12(address: integer, a1: integer, a2: integer, a3: integer, a4: integer, a5: integer, a6: integer, a7: integer, a8: integer, a9: integer, a10: integer, a11: integer, a12: integer) -> integer { return _runtime_native_ffi_call12(address, a1, a2, a3, a4, a5, a6, a7, a8, a9, a10, a11, a12) }
function winffi_call15(address: integer, a1: integer, a2: integer, a3: integer, a4: integer, a5: integer, a6: integer, a7: integer, a8: integer, a9: integer, a10: integer, a11: integer, a12: integer, a13: integer, a14: integer, a15: integer) -> integer { return _runtime_native_ffi_call15(address, a1, a2, a3, a4, a5, a6, a7, a8, a9, a10, a11, a12, a13, a14, a15) }
function winffi_call18(address: integer, a1: integer, a2: integer, a3: integer, a4: integer, a5: integer, a6: integer, a7: integer, a8: integer, a9: integer, a10: integer, a11: integer, a12: integer, a13: integer, a14: integer, a15: integer, a16: integer, a17: integer, a18: integer) -> integer { return _runtime_native_ffi_call18(address, a1, a2, a3, a4, a5, a6, a7, a8, a9, a10, a11, a12, a13, a14, a15, a16, a17, a18) }
function winffi_last_r2() -> integer { return _runtime_native_ffi_last_r2() }

function winffi_call(address: integer, arguments: [integer]) -> integer {
    let n = arguments.length()
    if n == 0 then { return winffi_call0(address) }
    if n == 1 then { return winffi_call1(address, arguments[0]) }
    if n == 2 then { return winffi_call2(address, arguments[0], arguments[1]) }
    if n == 3 then { return winffi_call3(address, arguments[0], arguments[1], arguments[2]) }
    if n == 4 then { return winffi_call4(address, arguments[0], arguments[1], arguments[2], arguments[3]) }
    if n == 5 then { return winffi_call5(address, arguments[0], arguments[1], arguments[2], arguments[3], arguments[4]) }
    if n == 6 then { return winffi_call6(address, arguments[0], arguments[1], arguments[2], arguments[3], arguments[4], arguments[5]) }
    if n == 7 then { return winffi_call7(address, arguments[0], arguments[1], arguments[2], arguments[3], arguments[4], arguments[5], arguments[6]) }
    if n == 8 then { return winffi_call8(address, arguments[0], arguments[1], arguments[2], arguments[3], arguments[4], arguments[5], arguments[6], arguments[7]) }
    errors.panic("winffi.call supports up to 8 integer/pointer arguments")
    return 0
}

function winffi_callback<T>(closure: T, argument_count: integer) -> Result<integer, Error> {
    let (status, payload) = _runtime_ffi_callback(closure, argument_count)
    if status == 0 then { return Result.ok(value: payload) }
    return Result.error(problem: errors.from_runtime(status, payload))
}

function winffi_callback_release(address: integer) -> Result<unit, Error> {
    let (status, payload) = _runtime_ffi_callback_release(address)
    if status == 0 then { return Result.ok(value: payload) }
    return Result.error(problem: errors.from_runtime(status, payload))
}

// ---- native memory helpers: minimal _runtime_mem_* + pure X conversion ----

function winffi_mem_alloc(size: integer) -> integer {
    return _runtime_mem_alloc(size)
}

function winffi_mem_free(pointer: integer) {
    _runtime_mem_free(pointer)
}

function winffi_mem_read(pointer: integer, length: integer) -> Bytes {
    return _runtime_mem_read(pointer, length)
}

function winffi_mem_write(pointer: integer, data: Bytes) -> integer {
    return _runtime_mem_write(pointer, data)
}

function winffi_utf16_units_to_text(units: [integer]) -> string {
    let mutable out = new_string_builder()
    let mutable index = 0
    while index < units.length() {
        let unit = units[index]
        if unit >= 55296 and unit <= 56319 and index + 1 < units.length() and units[index + 1] >= 56320 and units[index + 1] <= 57343 then {
            let code = 65536 + ((unit - 55296) << 10) + (units[index + 1] - 56320)
            out.append_char(code as character)
            index += 2
        } else {
            if unit >= 55296 and unit <= 57343 then {
                out.append_char(65533 as character)
            } else {
                out.append_char(unit as character)
            }
            index += 1
        }
    }
    return out.to_string()
}

function winffi_read_utf16_units(pointer: integer, max_chars: integer) -> [integer] {
    let mutable units: [integer] = []
    let mutable offset = 0
    while max_chars <= 0 or units.length() < max_chars {
        let chunk = winffi_mem_read(pointer + offset, 2)
        if bytes.length(chunk) < 2 then { break }
        let unit = bytes.at(chunk, 0) | (bytes.at(chunk, 1) << 8)
        if unit == 0 then { break }
        units.push(unit)
        offset += 2
    }
    return units
}

function winffi_mem_read_cstr(pointer: integer) -> string {
    if pointer == 0 then { return "" }
    return winffi_mem_read_cstr_bounded(pointer, 0)
}

function winffi_mem_read_cstr_bounded(pointer: integer, max_length: integer) -> string {
    if pointer == 0 then { return "" }
    let mutable limit = max_length
    if limit <= 0 then { limit = 1048576 }
    let data = bytes.new()
    let mutable offset = 0
    while offset < limit {
        let chunk = winffi_mem_read(pointer + offset, 1)
        if bytes.length(chunk) < 1 then { break }
        let byte = bytes.at(chunk, 0)
        if byte == 0 then { break }
        bytes.append(data, byte)
        offset += 1
    }
    return utf8.to_valid_string(data)
}

function winffi_mem_read_wstr(pointer: integer) -> string {
    if pointer == 0 then { return "" }
    return winffi_utf16_units_to_text(winffi_read_utf16_units(pointer, 0))
}

function winffi_mem_read_wstr_bounded(pointer: integer, max_chars: integer) -> string {
    if pointer == 0 then { return "" }
    let mutable limit = max_chars
    if limit <= 0 then { limit = 65536 }
    return winffi_utf16_units_to_text(winffi_read_utf16_units(pointer, limit))
}

function winffi_mem_write_cstr(pointer: integer, text: string) -> integer {
    if pointer == 0 then { return 0 }
    let data = bytes.new()
    bytes.append_bytes(data, bytes.from_string(text))
    bytes.append(data, 0)
    let _written = winffi_mem_write(pointer, data)
    return bytes.length(data)
}

function winffi_mem_write_wstr(pointer: integer, text: string) -> integer {
    if pointer == 0 then { return 0 }
    let data = utf8.utf16_le_encode(text)
    bytes.append(data, 0)
    bytes.append(data, 0)
    let _written = winffi_mem_write(pointer, data)
    return bytes.length(data)
}

function winffi_mem_alloc_cstr(text: string) -> integer {
    let data = bytes.new()
    bytes.append_bytes(data, bytes.from_string(text))
    bytes.append(data, 0)
    let pointer = winffi_mem_alloc(bytes.length(data))
    if pointer != 0 then {
        let _written = winffi_mem_write(pointer, data)
    }
    return pointer
}

function winffi_mem_alloc_wstr(text: string) -> integer {
    let data = utf8.utf16_le_encode(text)
    bytes.append(data, 0)
    bytes.append(data, 0)
    let pointer = winffi_mem_alloc(bytes.length(data))
    if pointer != 0 then {
        let _written = winffi_mem_write(pointer, data)
    }
    return pointer
}

// ---- typed little-endian memory wrappers (pure X over winffi_mem_*) ----

function winffi_mem_read_u16(pointer: integer, offset: integer) -> integer {
    let data = winffi_mem_read(pointer + offset, 2)
    if bytes.length(data) < 2 then { return 0 }
    return bytes.at(data, 0) + (bytes.at(data, 1) * 256)
}

function winffi_mem_read_u32(pointer: integer, offset: integer) -> integer {
    let data = winffi_mem_read(pointer + offset, 4)
    if bytes.length(data) < 4 then { return 0 }
    return bytes.at(data, 0) + (bytes.at(data, 1) * 256) + (bytes.at(data, 2) * 65536) + (bytes.at(data, 3) * 16777216)
}

function winffi_mem_read_u64(pointer: integer, offset: integer) -> integer {
    let low = winffi_mem_read_u32(pointer, offset)
    let high = winffi_mem_read_u32(pointer, offset + 4)
    return high * 4294967296 + low
}

function winffi_mem_write_u16(pointer: integer, offset: integer, value: integer) -> integer {
    let data = bytes.new()
    bytes.append(data, value & 255)
    bytes.append(data, (value / 256) & 255)
    return winffi_mem_write(pointer + offset, data)
}

function winffi_mem_write_u32(pointer: integer, offset: integer, value: integer) -> integer {
    let data = bytes.new()
    bytes.append(data, value & 255)
    bytes.append(data, (value / 256) & 255)
    bytes.append(data, (value / 65536) & 255)
    bytes.append(data, (value / 16777216) & 255)
    return winffi_mem_write(pointer + offset, data)
}

function winffi_mem_write_u64(pointer: integer, offset: integer, value: integer) -> integer {
    let low = value & 4294967295
    let high = (value / 4294967296) & 4294967295
    let written_low = winffi_mem_write_u32(pointer, offset, low)
    let written_high = winffi_mem_write_u32(pointer, offset + 4, high)
    return written_low + written_high
}

function winffi_mem_copy(destination: integer, source: integer, length: integer) -> integer {
    if length <= 0 then { return 0 }
    let data = winffi_mem_read(source, length)
    return winffi_mem_write(destination, data)
}

function winffi_mem_set(pointer: integer, value: integer, length: integer) -> integer {
    if length <= 0 then { return 0 }
    let data = bytes.new()
    let byte = value & 255
    let mutable index = 0
    while index < length {
        bytes.append(data, byte)
        index += 1
    }
    return winffi_mem_write(pointer, data)
}

function winffi_mem_alloc_zeroed(size: integer) -> integer {
    let pointer = winffi_mem_alloc(size)
    if pointer != 0 and size > 0 then {
        let _ = winffi_mem_set(pointer, 0, size)
    }
    return pointer
}
