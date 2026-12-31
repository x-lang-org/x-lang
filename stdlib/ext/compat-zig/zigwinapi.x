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
import winffi

record ZigWinApiLibraries {
    kernel32: integer,
    advapi32: integer,
}

constant ZIGWINAPI_LIBRARIES = ZigWinApiLibraries(kernel32: 0, advapi32: 0)

function zigwinapi_store_kernel32(mutable state: ZigWinApiLibraries, handle: integer) {
    state.kernel32 = handle
}

function zigwinapi_store_advapi32(mutable state: ZigWinApiLibraries, handle: integer) {
    state.advapi32 = handle
}

function zigwinapi_unsupported_error(message: string) -> Error {
    return errors.new(kind: ErrorKind.unsupported, message: message)
}

function zigwinapi_api_failure(message: string, code: integer) -> Error {
    return errors.new(kind: ErrorKind.other, message: message, code: code)
}

function zigwinapi_kernel32_handle() -> integer {
    if ZIGWINAPI_LIBRARIES.kernel32 != 0 then { return ZIGWINAPI_LIBRARIES.kernel32 }
    when winffi.load("kernel32.dll") is {
        Result.ok(value: handle) => {
            zigwinapi_store_kernel32(ZIGWINAPI_LIBRARIES, handle)
            return handle
        }
        Result.error(problem: _) => { return 0 }
    }
    return 0
}

function zigwinapi_advapi32_handle() -> integer {
    if ZIGWINAPI_LIBRARIES.advapi32 != 0 then { return ZIGWINAPI_LIBRARIES.advapi32 }
    when winffi.load("advapi32.dll") is {
        Result.ok(value: handle) => {
            zigwinapi_store_advapi32(ZIGWINAPI_LIBRARIES, handle)
            return handle
        }
        Result.error(problem: _) => { return 0 }
    }
    return 0
}

function zigwinapi_kernel32_proc(name: string) -> integer {
    let library = zigwinapi_kernel32_handle()
    if library == 0 then { return 0 }
    when winffi.lookup(library, name) is {
        Result.ok(value: address) => { return address }
        Result.error(problem: _) => { return 0 }
    }
    return 0
}

function zigwinapi_advapi32_proc(name: string) -> integer {
    let library = zigwinapi_advapi32_handle()
    if library == 0 then { return 0 }
    when winffi.lookup(library, name) is {
        Result.ok(value: address) => { return address }
        Result.error(problem: _) => { return 0 }
    }
    return 0
}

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
    if not os.is_windows() then {
        return Result.error(problem: zigwinapi_unsupported_error("windows.FillConsoleOutputCharacter"))
    }
    let address = zigwinapi_kernel32_proc("FillConsoleOutputCharacterW")
    if address == 0 then { return Result.error(problem: zigwinapi_api_failure("FillConsoleOutputCharacterW lookup failed", 126)) }
    let written_pointer = winffi.mem_alloc(4)
    let coord = (x & 65535) | ((y & 65535) << 16)
    let ok = winffi.call5(address, handle, ch & 65535, count, coord, written_pointer)
    if ok == 0 then {
        let code = zigwinapi_get_last_error()
        winffi.mem_free(written_pointer)
        return Result.error(problem: zigwinapi_api_failure("FillConsoleOutputCharacterW failed", code))
    }
    let written = winffi.mem_read_u32(written_pointer, 0)
    winffi.mem_free(written_pointer)
    return Result.ok(value: written)
}

function zigwinapi_console_get_cp(output: boolean) -> integer {
    if not os.is_windows() then { return 0 }
    let mutable name = "GetConsoleCP"
    if output then { name = "GetConsoleOutputCP" }
    let address = zigwinapi_kernel32_proc(name)
    if address == 0 then { return 0 }
    return winffi.call0(address)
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
    if not os.is_windows() then {
        return Result.error(problem: zigwinapi_unsupported_error("windows.ReadConsole"))
    }
    let address = zigwinapi_kernel32_proc("ReadConsoleW")
    if address == 0 then { return Result.error(problem: zigwinapi_api_failure("ReadConsoleW lookup failed", 126)) }
    let buffer = winffi.mem_alloc(2)
    let got_pointer = winffi.mem_alloc(4)
    let ok = winffi.call5(address, handle, buffer, 1, got_pointer, 0)
    if ok == 0 then {
        let code = zigwinapi_get_last_error()
        winffi.mem_free(buffer)
        winffi.mem_free(got_pointer)
        return Result.error(problem: zigwinapi_api_failure("ReadConsoleW failed", code))
    }
    let got = winffi.mem_read_u32(got_pointer, 0)
    winffi.mem_free(got_pointer)
    if got == 0 then {
        winffi.mem_free(buffer)
        return Result.ok(value: "")
    }
    let text = winffi.mem_read_wstr_bounded(buffer, got)
    winffi.mem_free(buffer)
    return Result.ok(value: text)
}

function zigwinapi_console_request_init(code: integer, payload: Bytes = bytes.new()) -> ZigWinConsoleRequest {
    return ZigWinConsoleRequest(code: code, payload: payload)
}

function zigwinapi_console_set_cp(cp: integer, output: boolean) -> Result<unit, Error> {
    if not os.is_windows() then {
        return Result.error(problem: zigwinapi_unsupported_error("windows.SetConsoleCP"))
    }
    let mutable name = "SetConsoleCP"
    if output then { name = "SetConsoleOutputCP" }
    let address = zigwinapi_kernel32_proc(name)
    if address == 0 then { return Result.error(problem: zigwinapi_api_failure("SetConsoleCP lookup failed", 126)) }
    let ok = winffi.call1(address, cp)
    if ok == 0 then {
        let code = zigwinapi_get_last_error()
        return Result.error(problem: zigwinapi_api_failure("SetConsoleCP failed", code))
    }
    return Result.ok(value: ())
}

function zigwinapi_console_set_cursor_position(handle: integer, x: integer, y: integer) -> Result<unit, Error> {
    if not os.is_windows() then {
        return Result.error(problem: zigwinapi_unsupported_error("windows.SetConsoleCursorPosition"))
    }
    let address = zigwinapi_kernel32_proc("SetConsoleCursorPosition")
    if address == 0 then { return Result.error(problem: zigwinapi_api_failure("SetConsoleCursorPosition lookup failed", 126)) }
    let coord = (x & 65535) | ((y & 65535) << 16)
    let ok = winffi.call2(address, handle, coord)
    if ok == 0 then {
        let code = zigwinapi_get_last_error()
        return Result.error(problem: zigwinapi_api_failure("SetConsoleCursorPosition failed", code))
    }
    return Result.ok(value: ())
}

function zigwinapi_console_set_mode(handle: integer, mode: integer) -> Result<unit, Error> {
    if not os.is_windows() then {
        return Result.error(problem: zigwinapi_unsupported_error("windows.SetConsoleMode"))
    }
    let address = zigwinapi_kernel32_proc("SetConsoleMode")
    if address == 0 then { return Result.error(problem: zigwinapi_api_failure("SetConsoleMode lookup failed", 126)) }
    let ok = winffi.call2(address, handle, mode)
    if ok == 0 then {
        let code = zigwinapi_get_last_error()
        return Result.error(problem: zigwinapi_api_failure("SetConsoleMode failed", code))
    }
    return Result.ok(value: ())
}

function zigwinapi_console_set_text_attribute(handle: integer, attr: integer) -> Result<unit, Error> {
    if not os.is_windows() then {
        return Result.error(problem: zigwinapi_unsupported_error("windows.SetConsoleTextAttribute"))
    }
    let address = zigwinapi_kernel32_proc("SetConsoleTextAttribute")
    if address == 0 then { return Result.error(problem: zigwinapi_api_failure("SetConsoleTextAttribute lookup failed", 126)) }
    let ok = winffi.call2(address, handle, attr & 65535)
    if ok == 0 then {
        let code = zigwinapi_get_last_error()
        return Result.error(problem: zigwinapi_api_failure("SetConsoleTextAttribute failed", code))
    }
    return Result.ok(value: ())
}

function zigwinapi_console_write(handle: integer, text: string) -> Result<integer, Error> {
    if not os.is_windows() then {
        return Result.error(problem: zigwinapi_unsupported_error("windows.WriteConsole"))
    }
    let address = zigwinapi_kernel32_proc("WriteConsoleW")
    if address == 0 then { return Result.error(problem: zigwinapi_api_failure("WriteConsoleW lookup failed", 126)) }
    let mutable units = 0
    let mutable index = 0
    while index < text.length() {
        if (text[index] as integer) >= 65536 then { units += 2 } else { units += 1 }
        index += 1
    }
    let buffer = winffi.mem_alloc_wstr(text)
    let written_pointer = winffi.mem_alloc(4)
    let ok = winffi.call5(address, handle, buffer, units, written_pointer, 0)
    if ok == 0 then {
        let code = zigwinapi_get_last_error()
        winffi.mem_free(buffer)
        winffi.mem_free(written_pointer)
        return Result.error(problem: zigwinapi_api_failure("WriteConsoleW failed", code))
    }
    let written = winffi.mem_read_u32(written_pointer, 0)
    winffi.mem_free(buffer)
    winffi.mem_free(written_pointer)
    return Result.ok(value: written)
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
    if not os.is_windows() then {
        return Result.error(problem: zigwinapi_unsupported_error("windows.CloseHandle"))
    }
    let address = zigwinapi_kernel32_proc("CloseHandle")
    if address == 0 then { return Result.error(problem: zigwinapi_api_failure("CloseHandle lookup failed", 126)) }
    let ok = winffi.call1(address, handle)
    if ok == 0 then {
        let code = zigwinapi_get_last_error()
        return Result.error(problem: zigwinapi_api_failure("CloseHandle failed", code))
    }
    return Result.ok(value: ())
}

function zigwinapi_volume_label(root: string) -> Result<string, Error> {
    if not os.is_windows() then {
        return Result.error(problem: zigwinapi_unsupported_error("windows.GetVolumeInformation"))
    }
    let address = zigwinapi_kernel32_proc("GetVolumeInformationW")
    if address == 0 then { return Result.error(problem: zigwinapi_api_failure("GetVolumeInformationW lookup failed", 126)) }
    let root_pointer = winffi.mem_alloc_wstr(root)
    let label_pointer = winffi.mem_alloc(261 * 2)
    let ok = winffi.call8(address, root_pointer, label_pointer, 261, 0, 0, 0, 0, 0)
    if ok == 0 then {
        let code = zigwinapi_get_last_error()
        winffi.mem_free(root_pointer)
        winffi.mem_free(label_pointer)
        return Result.error(problem: zigwinapi_api_failure("GetVolumeInformationW failed", code))
    }
    let label = winffi.mem_read_wstr(label_pointer)
    winffi.mem_free(root_pointer)
    winffi.mem_free(label_pointer)
    return Result.ok(value: label)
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
    if not os.is_windows() then {
        return Result.error(problem: zigwinapi_unsupported_error("windows.WaitNamedPipe"))
    }
    let address = zigwinapi_kernel32_proc("WaitNamedPipeW")
    if address == 0 then { return Result.error(problem: zigwinapi_api_failure("WaitNamedPipeW lookup failed", 126)) }
    let name_pointer = winffi.mem_alloc_wstr(name)
    let ok = winffi.call2(address, name_pointer, timeout)
    if ok == 0 then {
        let code = zigwinapi_get_last_error()
        winffi.mem_free(name_pointer)
        return Result.error(problem: zigwinapi_api_failure("WaitNamedPipeW failed", code))
    }
    winffi.mem_free(name_pointer)
    return Result.ok(value: ())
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
    if not os.is_windows() then {
        return Result.error(problem: zigwinapi_unsupported_error("windows.SetFileInformationByHandle"))
    }
    let address = zigwinapi_kernel32_proc("SetFileInformationByHandle")
    if address == 0 then { return Result.error(problem: zigwinapi_api_failure("SetFileInformationByHandle lookup failed", 126)) }
    let info = zigwinapi_file_rename_information_init(name, replace)
    let info_pointer = winffi.mem_alloc(bytes.length(info))
    let _written = winffi.mem_write(info_pointer, info)
    let ok = winffi.call4(address, handle, 3, info_pointer, bytes.length(info))
    if ok == 0 then {
        let code = zigwinapi_get_last_error()
        winffi.mem_free(info_pointer)
        return Result.error(problem: zigwinapi_api_failure("SetFileInformationByHandle failed", code))
    }
    winffi.mem_free(info_pointer)
    return Result.ok(value: ())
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
    if not os.is_windows() then {
        return Result.error(problem: zigwinapi_unsupported_error("windows.GetFileInformationByHandleEx"))
    }
    if size <= 0 or size > 1048576 then {
        return Result.error(problem: errors.new(
            kind: ErrorKind.invalid_input,
            message: "windows.fileInfo: invalid size"))
    }
    let address = zigwinapi_kernel32_proc("GetFileInformationByHandleEx")
    if address == 0 then { return Result.error(problem: zigwinapi_api_failure("GetFileInformationByHandleEx lookup failed", 126)) }
    let buffer = winffi.mem_alloc(size)
    let ok = winffi.call4(address, handle, class, buffer, size)
    if ok == 0 then {
        let code = zigwinapi_get_last_error()
        winffi.mem_free(buffer)
        return Result.error(problem: zigwinapi_api_failure("GetFileInformationByHandleEx failed", code))
    }
    let data = winffi.mem_read(buffer, size)
    winffi.mem_free(buffer)
    return Result.ok(value: data)
}

function zigwinapi_get_last_error() -> integer {
    return _runtime_win_get_last_error()
}

function zigwinapi_set_last_error(code: integer) {
    _runtime_win_set_last_error(code)
}

function zigwinapi_process_heap() -> integer {
    if not os.is_windows() then { return 0 }
    let address = zigwinapi_kernel32_proc("GetProcessHeap")
    if address == 0 then { return 0 }
    return winffi.call0(address)
}

function zigwinapi_io_reparse_tag_cloud() -> integer { return 2415919130 }
function zigwinapi_io_reparse_tag_wci() -> integer { return 2147483672 }
function zigwinapi_io_reparse_tag_wci_link() -> integer { return 2147483673 }

function zigwinapi_is_processor_feature_present(feature: integer) -> boolean {
    if not os.is_windows() then { return false }
    let address = zigwinapi_kernel32_proc("IsProcessorFeaturePresent")
    if address == 0 then { return false }
    return winffi.call1(address, feature) != 0
}

function zigwinapi_reg_query(subkey: string, value: string) -> Result<Bytes, Error> {
    if not os.is_windows() then {
        return Result.error(problem: zigwinapi_unsupported_error("windows.registry.query"))
    }
    let address = zigwinapi_advapi32_proc("RegGetValueW")
    if address == 0 then { return Result.error(problem: zigwinapi_api_failure("RegGetValueW lookup failed", 126)) }
    let subkey_pointer = winffi.mem_alloc_wstr(subkey)
    let value_pointer = winffi.mem_alloc_wstr(value)
    let size_pointer = winffi.mem_alloc(4)
    let root = -2147483646
    let first = winffi.call7(address, root, subkey_pointer, value_pointer, 65535, 0, 0, size_pointer)
    if first != 0 then {
        winffi.mem_free(subkey_pointer)
        winffi.mem_free(value_pointer)
        winffi.mem_free(size_pointer)
        return Result.error(problem: zigwinapi_api_failure("RegGetValueW failed", first))
    }
    let size = winffi.mem_read_u32(size_pointer, 0)
    let data_pointer = winffi.mem_alloc(size)
    let second = winffi.call7(address, root, subkey_pointer, value_pointer, 65535, 0, data_pointer, size_pointer)
    if second != 0 then {
        winffi.mem_free(subkey_pointer)
        winffi.mem_free(value_pointer)
        winffi.mem_free(size_pointer)
        winffi.mem_free(data_pointer)
        return Result.error(problem: zigwinapi_api_failure("RegGetValueW failed", second))
    }
    let data = winffi.mem_read(data_pointer, size)
    winffi.mem_free(subkey_pointer)
    winffi.mem_free(value_pointer)
    winffi.mem_free(size_pointer)
    winffi.mem_free(data_pointer)
    return Result.ok(value: data)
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
    if not os.is_windows() then {
        return Result.error(problem: zigwinapi_unsupported_error("windows.GetSystemDirectory"))
    }
    let address = zigwinapi_kernel32_proc("GetSystemDirectoryW")
    if address == 0 then { return Result.error(problem: zigwinapi_api_failure("GetSystemDirectoryW lookup failed", 126)) }
    let buffer = winffi.mem_alloc(520 * 2)
    let length = winffi.call2(address, buffer, 520)
    if length == 0 or length >= 520 then {
        let code = zigwinapi_get_last_error()
        winffi.mem_free(buffer)
        return Result.error(problem: zigwinapi_api_failure("GetSystemDirectoryW failed", code))
    }
    let data = winffi.mem_read(buffer, length * 2)
    let out = bytes.new()
    bytes.append_bytes(out, data)
    bytes.append(out, 0)
    bytes.append(out, 0)
    winffi.mem_free(buffer)
    return Result.ok(value: out)
}
