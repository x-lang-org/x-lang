// X standard library compatibility layer: Zig Windows helpers (module zigwinapi)
//
// Genuine wrappers over the runtime Win32 primitives (last error, process heap,
// console I/O/modes/code pages, volume labels, file renames, file information,
// named-pipe waits, captured CPU context, PEB/TEB, system directory and
// registry queries) plus pure X structure/string helpers used by std.os.windows.

module zigwinapi

import bytes
import errors
import format
import strings
import os

record ZigWinWsabuf {
    length: integer,
    buf: Bytes,
}

record ZigWinConsoleRequest {
    code: integer,
    payload: Bytes,
}

record ZigWinFileInformationIterator {
    entries: [string],
    index: integer,
}

function zigwinapi_byte(data: Bytes, index: integer) -> integer {
    let item = bytes.get(data, index)
    when item is {
        Option.some(value: v) => { return v }
        Option.none => { return 0 }
    }
    return 0
}

function zigwinapi_utf16le_at(data: Bytes, offset: integer) -> string {
    let mutable out = new_string_builder()
    let mutable i = offset
    let length = bytes.length(data)
    while i + 1 < length {
        let lo = zigwinapi_byte(data, i)
        let hi = zigwinapi_byte(data, i + 1)
        let code = lo | (hi << 8)
        if code == 0 then { break }
        if code >= 32 then {
            out.append_char(code as character)
        }
        i = i + 2
    }
    return out.to_string()
}

function zigwinapi_utf16le_from_string(text: string) -> Bytes {
    let out = bytes.new(text.length() * 2 + 2)
    let mutable i = 0
    while i < text.length() {
        let code = text[i] as integer
        bytes.append(out, code & 255)
        bytes.append(out, (code >> 8) & 255)
        i = i + 1
    }
    bytes.append(out, 0)
    bytes.append(out, 0)
    return out
}

function zigwinapi_wsabuf(length: integer, buf: Bytes) -> ZigWinWsabuf {
    return ZigWinWsabuf(length: length, buf: buf)
}

function zigwinapi_console_fill(handle: integer, ch: integer, attr: integer, x: integer, y: integer, count: integer) -> Result<integer, Error> {
    let (status, payload) = _runtime_win_fill_console(handle, ch, attr, x, y, count)
    if status == 0 then { return Result.ok(value: payload) }
    return Result.error(problem: errors.from_runtime(status, payload))
}

function zigwinapi_console_get_cp(output: boolean) -> integer {
    return _runtime_win_console_cp(output)
}

function zigwinapi_console_header_with(request: integer, payload: Bytes) -> ZigWinConsoleRequest {
    return ZigWinConsoleRequest(code: request, payload: payload)
}

function zigwinapi_console_header_with_init(request: integer, payload: Bytes) -> ZigWinConsoleRequest {
    return ZigWinConsoleRequest(code: request, payload: payload)
}

function zigwinapi_console_header_with_operate(handle: integer, request: ZigWinConsoleRequest) -> Result<integer, Error> {
    if request.code == 1 then {
        return zigwinapi_console_write(handle, bytes.to_string(request.payload))
    }
    if request.code == 2 then {
        return zigwinapi_console_set_mode(handle, 0)
    }
    return Result.error(problem: errors.new(kind: ErrorKind.unsupported, message: "unsupported console user IO request"))
}

function zigwinapi_console_header_with_request(request: ZigWinConsoleRequest) -> integer {
    return request.code
}

function zigwinapi_console_read_output_character(handle: integer) -> Result<string, Error> {
    let (status, payload) = _runtime_win_read_console(handle, 1)
    if status == 0 then {
        let text = bytes.to_string(payload)
        when text is {
            Result.ok(value: s) => { return Result.ok(value: s) }
            Result.error(problem: e) => { return Result.error(problem: e) }
        }
    }
    return Result.error(problem: errors.from_runtime(status, payload))
}

function zigwinapi_console_request_init(code: integer, payload: Bytes = bytes.new()) -> ZigWinConsoleRequest {
    return ZigWinConsoleRequest(code: code, payload: payload)
}

function zigwinapi_console_set_cp(cp: integer, output: boolean) -> Result<unit, Error> {
    let (status, payload) = _runtime_win_set_console_cp(cp, output)
    if status == 0 then { return Result.ok(value: payload) }
    return Result.error(problem: errors.from_runtime(status, payload))
}

function zigwinapi_console_set_cursor_position(handle: integer, x: integer, y: integer) -> Result<unit, Error> {
    let (status, payload) = _runtime_win_set_cursor_position(handle, x, y)
    if status == 0 then { return Result.ok(value: payload) }
    return Result.error(problem: errors.from_runtime(status, payload))
}

function zigwinapi_console_set_mode(handle: integer, mode: integer) -> Result<unit, Error> {
    let (status, payload) = _runtime_win_set_console_mode(handle, mode)
    if status == 0 then { return Result.ok(value: payload) }
    return Result.error(problem: errors.from_runtime(status, payload))
}

function zigwinapi_console_set_text_attribute(handle: integer, attr: integer) -> Result<unit, Error> {
    let (status, payload) = _runtime_win_set_text_attribute(handle, attr)
    if status == 0 then { return Result.ok(value: payload) }
    return Result.error(problem: errors.from_runtime(status, payload))
}

function zigwinapi_console_write(handle: integer, text: string) -> Result<integer, Error> {
    let (status, payload) = _runtime_win_write_console(handle, text)
    if status == 0 then { return Result.ok(value: payload) }
    return Result.error(problem: errors.from_runtime(status, payload))
}

function zigwinapi_context_get_regs() -> Result<[integer], Error> {
    let (status, payload) = _runtime_win_get_regs()
    if status == 0 then { return Result.ok(value: payload) }
    return Result.error(problem: errors.from_runtime(status, payload))
}

function zigwinapi_get_regs() -> Result<[integer], Error> {
    return zigwinapi_context_get_regs()
}

function zigwinapi_set_ip(registers: [integer], ip: integer) -> [integer] {
    let mutable out = registers
    if out.length() > 16 then { out[16] = ip }
    return out
}

function zigwinapi_set_sp(registers: [integer], sp: integer) -> [integer] {
    let mutable out = registers
    if out.length() > 7 then { out[7] = sp }
    return out
}

function zigwinapi_close_handle(handle: integer) -> Result<unit, Error> {
    let (status, payload) = _runtime_win_close_handle(handle)
    if status == 0 then { return Result.ok(value: payload) }
    return Result.error(problem: errors.from_runtime(status, payload))
}

function zigwinapi_volume_label(root: string) -> Result<string, Error> {
    let (status, payload) = _runtime_win_volume_label(root)
    if status == 0 then { return Result.ok(value: payload) }
    return Result.error(problem: errors.from_runtime(status, payload))
}

function zigwinapi_file_notify_file_name(data: Bytes, offset: integer = 0) -> string {
    return zigwinapi_utf16le_at(data, offset)
}

function zigwinapi_pipe_wait_for_buffer_init(name: string) -> string {
    return name
}

function zigwinapi_pipe_wait_for_buffer_get_name(name: string) -> string {
    return name
}

function zigwinapi_pipe_wait_for_buffer_to_buffer(name: string) -> Bytes {
    return zigwinapi_utf16le_from_string(name)
}

function zigwinapi_pipe_wait(name: string, timeout: integer) -> Result<unit, Error> {
    let (status, payload) = _runtime_win_pipe_wait(name, timeout)
    if status == 0 then { return Result.ok(value: payload) }
    return Result.error(problem: errors.from_runtime(status, payload))
}

function zigwinapi_file_rename_information_init(name: string, replace: boolean = false, root_directory: integer = 0) -> Bytes {
    let encoded = zigwinapi_utf16le_from_string(name)
    let out = bytes.new(20 + bytes.length(encoded))
    let flag = zigwinapi_bool_byte(replace)
    bytes.append(out, flag)
    let mutable i = 0
    while i < 7 {
        bytes.append(out, 0)
        i = i + 1
    }
    let root_bytes = zigwinapi_u64_bytes(root_directory)
    bytes.append_bytes(out, root_bytes)
    let length_bytes = zigwinapi_u32_bytes(bytes.length(encoded) - 2)
    bytes.append_bytes(out, length_bytes)
    bytes.append_bytes(out, encoded)
    return out
}

function zigwinapi_bool_byte(value: boolean) -> integer {
    if value then { return 1 }
    return 0
}

function zigwinapi_u32_bytes(value: integer) -> Bytes {
    let out = bytes.new(4)
    bytes.append(out, value & 255)
    bytes.append(out, (value >> 8) & 255)
    bytes.append(out, (value >> 16) & 255)
    bytes.append(out, (value >> 24) & 255)
    return out
}

function zigwinapi_u64_bytes(value: integer) -> Bytes {
    let out = bytes.new(8)
    let mutable i = 0
    while i < 8 {
        bytes.append(out, (value >> (8 * i)) & 255)
        i = i + 1
    }
    return out
}

function zigwinapi_file_rename_information_get_file_name(data: Bytes) -> string {
    if bytes.length(data) < 20 then { return "" }
    return zigwinapi_utf16le_at(data, 20)
}

function zigwinapi_file_rename(handle: integer, name: string, replace: boolean = false) -> Result<unit, Error> {
    let (status, payload) = _runtime_win_rename(handle, name, replace)
    if status == 0 then { return Result.ok(value: payload) }
    return Result.error(problem: errors.from_runtime(status, payload))
}

function zigwinapi_file_information_iterator_init(entries: [string]) -> ZigWinFileInformationIterator {
    return ZigWinFileInformationIterator(entries: entries, index: 0)
}

function zigwinapi_file_information_iterator_next(mutable iterator: ZigWinFileInformationIterator) -> Option<string> {
    if iterator.index >= iterator.entries.length() then { return Option.none }
    let value = iterator.entries[iterator.index]
    iterator.index = iterator.index + 1
    return Option.some(value: value)
}

function zigwinapi_file_info(handle: integer, class: integer, size: integer) -> Result<Bytes, Error> {
    let (status, payload) = _runtime_win_file_info(handle, class, size)
    if status == 0 then { return Result.ok(value: payload) }
    return Result.error(problem: errors.from_runtime(status, payload))
}

function zigwinapi_get_last_error() -> integer {
    return _runtime_win_get_last_error()
}

function zigwinapi_set_last_error(code: integer) {
    _runtime_win_set_last_error(code)
}

function zigwinapi_process_heap() -> integer {
    return _runtime_win_process_heap()
}

function zigwinapi_io_reparse_tag_cloud() -> integer { return 2415919130 }
function zigwinapi_io_reparse_tag_wci() -> integer { return 2147483672 }
function zigwinapi_io_reparse_tag_wci_link() -> integer { return 2147483673 }

function zigwinapi_is_processor_feature_present(feature: integer) -> boolean {
    return _runtime_win_is_processor_feature_present(feature)
}

function zigwinapi_reg_query(subkey: string, value: string) -> Result<Bytes, Error> {
    let (status, payload) = _runtime_win_reg_query(subkey, value)
    if status == 0 then { return Result.ok(value: payload) }
    return Result.error(problem: errors.from_runtime(status, payload))
}

function zigwinapi_page_from_protection(protection: integer) -> integer {
    return (protection >> 8) & 255
}

function zigwinapi_ps_attribute_type_construct(value: integer) -> integer {
    return value & 255
}

function zigwinapi_cert_chain_policy_from_string(text: string) -> integer {
    let lower = strings.to_ascii_lower(text)
    if lower == "ssl" then { return 1 }
    if lower == "basic" then { return 2 }
    if lower == "authenticode" then { return 3 }
    return 0
}

function zigwinapi_cert_store_prov_from_string(text: string) -> integer {
    let lower = strings.to_ascii_lower(text)
    if lower == "memory" then { return 1 }
    if lower == "file" then { return 2 }
    if lower == "registry" then { return 3 }
    return 0
}

function zigwinapi_hcertchainengine_from_handle(handle: integer) -> integer {
    return handle
}

function zigwinapi_error_bug(code: integer) -> Result<unit, Error> {
    return Result.error(problem: errors.new(kind: ErrorKind.other, message: "windows error bug " + format.integer(code), code: code))
}

function zigwinapi_status_bug(code: integer) -> Result<unit, Error> {
    return Result.error(problem: errors.new(kind: ErrorKind.other, message: "windows status bug 0x" + format.integer(code, 16), code: code))
}

function zigwinapi_unexpected_error(code: integer) -> Result<unit, Error> {
    return zigwinapi_error_bug(code)
}

function zigwinapi_unexpected_status(code: integer) -> Result<unit, Error> {
    return zigwinapi_status_bug(code)
}

function zigwinapi_peb() -> integer {
    return _runtime_win_peb()
}

function zigwinapi_teb() -> integer {
    return _runtime_win_teb()
}

function zigwinapi_system_directory_wtf16_le() -> Result<Bytes, Error> {
    let (status, payload) = _runtime_win_system_directory()
    if status == 0 then {
        return Result.ok(value: zigwinapi_utf16le_from_string(payload))
    }
    return Result.error(problem: errors.from_runtime(status, payload))
}
