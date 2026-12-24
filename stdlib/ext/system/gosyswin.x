// X standard library compatibility layer: Go syscall Windows core APIs
// (module gosyswin)
//
// Genuine Win32 implementations for command line/environment handling, console
// I/O, file metadata/find/change notifications, memory mapping, processes,
// toolhelp snapshots, I/O completion ports and related kernel32 entry points.
// All calls go through gowinffi's real DLL FFI and native memory helpers.

module gosyswin

import bytes
import errors
import filesystem
import format
import gowinffi
import os
import strings
import syscall
import utf8

record GowinEnvironmentBlock {
    handle: integer,
    entries: [string],
}

record GowinFindData {
    fileattributes: integer,
    creationtime: Filetime,
    lastaccesstime: Filetime,
    lastwritetime: Filetime,
    filesizehigh: integer,
    filesizelow: integer,
    reserved0: integer,
    reserved1: integer,
    file_name: string,
    alternate_file_name: string,
}

record GowinFindFirstResult {
    handle: integer,
    data: GowinFindData,
}

record GowinProcessTimes {
    creationtime: Filetime,
    exittime: Filetime,
    kerneltime: Filetime,
    usertime: Filetime,
}

record GowinProcessEntry32 {
    size: integer,
    usage: integer,
    processid: integer,
    defaultheapid: integer,
    moduleid: integer,
    threads: integer,
    parentprocessid: integer,
    priclassbase: integer,
    flags: integer,
    exefile: string,
}

record GowinQueuedCompletionStatus {
    bytes_transferred: integer,
    completion_key: integer,
    overlapped: integer,
}

// ---- command line and environment ------------------------------------------

function gosyswin_get_command_line() -> string {
    let found = gowinffi.api("kernel32.dll", "GetCommandLineW")
    when found is {
        Result.ok(value: address) => {
            let pointer = gowinffi.call_address(address, [])
            return gowinffi.read_wstr(pointer)
        }
        Result.error(problem: _) => { }
    }
    return ""
}

function gosyswin_command_line_to_argv(cmd: string) -> Result<[string], Error> {
    let found = gowinffi.api("shell32.dll", "CommandLineToArgvW")
    let mutable address = 0
    when found is {
        Result.ok(value: proc) => { address = proc }
        Result.error(problem: e) => { return Result.error(problem: e) }
    }
    let cmd_ptr = gowinffi.alloc_wstr(cmd)
    let argc_ptr = _runtime_mem_alloc(4)
    gowinffi.write_u32(argc_ptr, 0, 0)
    let result = gowinffi.call_raw(address, [cmd_ptr, argc_ptr])
    let argv_ptr = result.r1
    if argv_ptr == 0 then {
        let mutable code = result.errno
        _runtime_mem_free(cmd_ptr)
        _runtime_mem_free(argc_ptr)
        if code == 0 then { code = 87 }
        return Result.error(problem: gowinffi.win_error_code(code))
    }
    let argc = gowinffi.read_u32(argc_ptr, 0)
    let mutable items: [string] = []
    let mutable i = 0
    while i < argc {
        let item_ptr = gowinffi.read_pointer(argv_ptr, i * 8)
        items.push(gowinffi.read_wstr(item_ptr))
        i += 1
    }
    let freed = gowinffi.local_free(argv_ptr)
    _runtime_mem_free(cmd_ptr)
    _runtime_mem_free(argc_ptr)
    when freed is {
        Result.ok(value: _) => { }
        Result.error(problem: _) => { }
    }
    return Result.ok(value: items)
}

function gosyswin_get_environment_strings() -> Result<GowinEnvironmentBlock, Error> {
    let found = gowinffi.api("kernel32.dll", "GetEnvironmentStringsW")
    let mutable address = 0
    when found is {
        Result.ok(value: proc) => { address = proc }
        Result.error(problem: e) => { return Result.error(problem: e) }
    }
    let result = gowinffi.call_raw(address, [])
    let block = result.r1
    if block == 0 then {
        let mutable code = result.errno
        if code == 0 then { code = 1 }
        return Result.error(problem: gowinffi.win_error_code(code))
    }
    let mutable entries: [string] = []
    let mutable offset = 0
    let mutable keep_going = true
    while keep_going {
        let units = gowinffi.wide_z_length(block + offset)
        if units == 0 then {
            keep_going = false
        } else {
            entries.push(gowinffi.read_utf16(block + offset, units))
            offset += (units + 1) * 2
        }
    }
    return Result.ok(value: GowinEnvironmentBlock(handle: block, entries: entries))
}

function gosyswin_free_environment_strings(envs: GowinEnvironmentBlock) -> Result<unit, Error> {
    if envs.handle == 0 then { return Result.ok(value: ()) }
    let found = gowinffi.api("kernel32.dll", "FreeEnvironmentStringsW")
    let mutable address = 0
    when found is {
        Result.ok(value: proc) => { address = proc }
        Result.error(problem: e) => { return Result.error(problem: e) }
    }
    let result = gowinffi.call_raw(address, [envs.handle])
    if result.r1 != 0 then { return Result.ok(value: ()) }
    let mutable code = result.errno
    if code == 0 then { code = 1 }
    return Result.error(problem: gowinffi.win_error_code(code))
}

// ---- version and startup info ----------------------------------------------

function gosyswin_get_version() -> Result<integer, Error> {
    let found = gowinffi.api("kernel32.dll", "GetVersion")
    let mutable address = 0
    when found is {
        Result.ok(value: proc) => { address = proc }
        Result.error(problem: e) => { return Result.error(problem: e) }
    }
    let result = gowinffi.call_raw(address, [])
    let version = result.r1 & 4294967295
    if version == 0 then {
        let mutable code = result.errno
        if code == 0 then { code = 1 }
        return Result.error(problem: gowinffi.win_error_code(code))
    }
    return Result.ok(value: version)
}

function gosyswin_get_startup_info() -> Result<StartupInfo, Error> {
    let found = gowinffi.api("kernel32.dll", "GetStartupInfoW")
    let mutable address = 0
    when found is {
        Result.ok(value: proc) => { address = proc }
        Result.error(problem: e) => { return Result.error(problem: e) }
    }
    let buffer = _runtime_mem_alloc(104)
    gowinffi.write_u32(buffer, 0, 104)
    let result = gowinffi.call_raw(address, [buffer])
    if result.r1 == 0 and result.errno != 0 then {
        let mutable code = result.errno
        _runtime_mem_free(buffer)
        return Result.error(problem: gowinffi.win_error_code(code))
    }
    let info = StartupInfo(
        cb: gowinffi.read_u32(buffer, 0),
        desktop: gowinffi.read_pointer(buffer, 16),
        title: gowinffi.read_pointer(buffer, 24),
        x: gowinffi.read_u32(buffer, 32),
        y: gowinffi.read_u32(buffer, 36),
        xsize: gowinffi.read_u32(buffer, 40),
        ysize: gowinffi.read_u32(buffer, 44),
        xcountchars: gowinffi.read_u32(buffer, 48),
        ycountchars: gowinffi.read_u32(buffer, 52),
        fillattribute: gowinffi.read_u32(buffer, 56),
        flags: gowinffi.read_u32(buffer, 60),
        showwindow: gowinffi.read_u16(buffer, 64),
        stdinput: gowinffi.read_pointer(buffer, 80),
        stdoutput: gowinffi.read_pointer(buffer, 88),
        stderr: gowinffi.read_pointer(buffer, 96))
    _runtime_mem_free(buffer)
    return Result.ok(value: info)
}

// ---- console ---------------------------------------------------------------

function gosyswin_get_console_mode(console: integer) -> Result<integer, Error> {
    let found = gowinffi.api("kernel32.dll", "GetConsoleMode")
    let mutable address = 0
    when found is {
        Result.ok(value: proc) => { address = proc }
        Result.error(problem: e) => { return Result.error(problem: e) }
    }
    let out = _runtime_mem_alloc(4)
    let result = gowinffi.call_raw(address, [console, out])
    let mode = gowinffi.read_u32(out, 0)
    _runtime_mem_free(out)
    if result.r1 == 0 then {
        let mutable code = result.errno
        if code == 0 then { code = 6 }
        return Result.error(problem: gowinffi.win_error_code(code))
    }
    return Result.ok(value: mode)
}

function gosyswin_write_console(console: integer, text: string) -> Result<integer, Error> {
    let found = gowinffi.api("kernel32.dll", "WriteConsoleW")
    let mutable address = 0
    when found is {
        Result.ok(value: proc) => { address = proc }
        Result.error(problem: e) => { return Result.error(problem: e) }
    }
    let units = gowinffi.utf16_units(text)
    let buffer = gowinffi.alloc_wstr(text)
    let written_ptr = _runtime_mem_alloc(4)
    let result = gowinffi.call_raw(address, [console, buffer, units, written_ptr, 0])
    let written = gowinffi.read_u32(written_ptr, 0)
    _runtime_mem_free(buffer)
    _runtime_mem_free(written_ptr)
    if result.r1 == 0 then {
        let mutable code = result.errno
        if code == 0 then { code = 6 }
        return Result.error(problem: gowinffi.win_error_code(code))
    }
    return Result.ok(value: written)
}

function gosyswin_read_console(console: integer, max_chars: integer) -> Result<string, Error> {
    if max_chars <= 0 or max_chars > 1048576 then {
        return Result.error(problem: gowinffi.win_error_code(87))
    }
    let found = gowinffi.api("kernel32.dll", "ReadConsoleW")
    let mutable address = 0
    when found is {
        Result.ok(value: proc) => { address = proc }
        Result.error(problem: e) => { return Result.error(problem: e) }
    }
    let buffer = _runtime_mem_alloc(max_chars * 2 + 2)
    let read_ptr = _runtime_mem_alloc(4)
    gowinffi.write_u32(read_ptr, 0, 0)
    let result = gowinffi.call_raw(address, [console, buffer, max_chars, read_ptr, 0])
    let units = gowinffi.read_u32(read_ptr, 0)
    let mutable text = ""
    if result.r1 != 0 then {
        text = gowinffi.read_utf16(buffer, units)
    }
    _runtime_mem_free(buffer)
    _runtime_mem_free(read_ptr)
    if result.r1 == 0 then {
        let mutable code = result.errno
        if code == 0 then { code = 6 }
        return Result.error(problem: gowinffi.win_error_code(code))
    }
    return Result.ok(value: text)
}

// ---- files, handles and file metadata --------------------------------------

function gosyswin_close_handle(handle: integer) -> Result<unit, Error> {
    let found = gowinffi.api("kernel32.dll", "CloseHandle")
    let mutable address = 0
    when found is {
        Result.ok(value: proc) => { address = proc }
        Result.error(problem: e) => { return Result.error(problem: e) }
    }
    let result = gowinffi.call_raw(address, [handle])
    if result.r1 != 0 then { return Result.ok(value: ()) }
    let mutable code = result.errno
    if code == 0 then { code = 6 }
    return Result.error(problem: gowinffi.win_error_code(code))
}

function gosyswin_get_file_type(filehandle: integer) -> Result<integer, Error> {
    let found = gowinffi.api("kernel32.dll", "GetFileType")
    let mutable address = 0
    when found is {
        Result.ok(value: proc) => { address = proc }
        Result.error(problem: e) => { return Result.error(problem: e) }
    }
    gowinffi.set_last_error(0)
    let result = gowinffi.call_raw(address, [filehandle])
    let kind = result.r1 & 4294967295
    if kind != 0 then { return Result.ok(value: kind) }
    if result.errno == 0 then { return Result.ok(value: 0) }
    return Result.error(problem: gowinffi.win_error_code(result.errno))
}

function gosyswin_get_file_information_by_handle(handle: integer) -> Result<ByHandleFileInformation, Error> {
    let found = gowinffi.api("kernel32.dll", "GetFileInformationByHandle")
    let mutable address = 0
    when found is {
        Result.ok(value: proc) => { address = proc }
        Result.error(problem: e) => { return Result.error(problem: e) }
    }
    let buffer = _runtime_mem_alloc(52)
    let result = gowinffi.call_raw(address, [handle, buffer])
    if result.r1 == 0 then {
        let mutable code = result.errno
        _runtime_mem_free(buffer)
        if code == 0 then { code = 6 }
        return Result.error(problem: gowinffi.win_error_code(code))
    }
    let info = ByHandleFileInformation(
        fileattributes: gowinffi.read_u32(buffer, 0),
        creationtime: gowinffi.read_filetime(buffer, 4),
        lastaccesstime: gowinffi.read_filetime(buffer, 12),
        lastwritetime: gowinffi.read_filetime(buffer, 20),
        volumeserialnumber: gowinffi.read_u32(buffer, 28),
        filesizehigh: gowinffi.read_u32(buffer, 32),
        filesizelow: gowinffi.read_u32(buffer, 36),
        numberoflinks: gowinffi.read_u32(buffer, 40),
        fileindexhigh: gowinffi.read_u32(buffer, 44),
        fileindexlow: gowinffi.read_u32(buffer, 48))
    _runtime_mem_free(buffer)
    return Result.ok(value: info)
}

function gosyswin_set_file_time(handle: integer, creation_time: Option<Filetime>, access_time: Option<Filetime>, write_time: Option<Filetime>) -> Result<unit, Error> {
    let found = gowinffi.api("kernel32.dll", "SetFileTime")
    let mutable address = 0
    when found is {
        Result.ok(value: proc) => { address = proc }
        Result.error(problem: e) => { return Result.error(problem: e) }
    }
    let mutable cptr = 0
    let mutable aptr = 0
    let mutable wptr = 0
    when creation_time is {
        Option.some(value: ft) => {
            cptr = _runtime_mem_alloc(8)
            gowinffi.write_filetime(cptr, 0, ft)
        }
        Option.none => { }
    }
    when access_time is {
        Option.some(value: ft) => {
            aptr = _runtime_mem_alloc(8)
            gowinffi.write_filetime(aptr, 0, ft)
        }
        Option.none => { }
    }
    when write_time is {
        Option.some(value: ft) => {
            wptr = _runtime_mem_alloc(8)
            gowinffi.write_filetime(wptr, 0, ft)
        }
        Option.none => { }
    }
    let result = gowinffi.call_raw(address, [handle, cptr, aptr, wptr])
    if cptr != 0 then { _runtime_mem_free(cptr) }
    if aptr != 0 then { _runtime_mem_free(aptr) }
    if wptr != 0 then { _runtime_mem_free(wptr) }
    if result.r1 != 0 then { return Result.ok(value: ()) }
    let mutable code = result.errno
    if code == 0 then { code = 6 }
    return Result.error(problem: gowinffi.win_error_code(code))
}

function gosyswin_set_file_attributes(name: string, attrs: integer) -> Result<unit, Error> {
    let found = gowinffi.api("kernel32.dll", "SetFileAttributesW")
    let mutable address = 0
    when found is {
        Result.ok(value: proc) => { address = proc }
        Result.error(problem: e) => { return Result.error(problem: e) }
    }
    let name_ptr = gowinffi.alloc_wstr(name)
    let result = gowinffi.call_raw(address, [name_ptr, attrs])
    _runtime_mem_free(name_ptr)
    if result.r1 == 0 then {
        let mutable code = result.errno
        if code == 0 then { code = 1 }
        return Result.error(problem: gowinffi.win_error_code(code))
    }
    return Result.ok(value: ())
}

function gosyswin_set_handle_information(handle: integer, mask: integer, flags: integer) -> Result<unit, Error> {
    let found = gowinffi.api("kernel32.dll", "SetHandleInformation")
    let mutable address = 0
    when found is {
        Result.ok(value: proc) => { address = proc }
        Result.error(problem: e) => { return Result.error(problem: e) }
    }
    let result = gowinffi.call_raw(address, [handle, mask, flags])
    if result.r1 != 0 then { return Result.ok(value: ()) }
    let mutable code = result.errno
    if code == 0 then { code = 6 }
    return Result.error(problem: gowinffi.win_error_code(code))
}

function gosyswin_close_on_exec(fd: integer) {
    let result = gosyswin_set_handle_information(fd, 1, 0)
    when result is {
        Result.ok(value: _) => { }
        Result.error(problem: _) => { }
    }
}

function gosyswin_duplicate_handle(source_process: integer, source_handle: integer, target_process: integer, desired_access: integer, inherit_handle: boolean, options: integer) -> Result<integer, Error> {
    let found = gowinffi.api("kernel32.dll", "DuplicateHandle")
    let mutable address = 0
    when found is {
        Result.ok(value: proc) => { address = proc }
        Result.error(problem: e) => { return Result.error(problem: e) }
    }
    let out = _runtime_mem_alloc(8)
    let mutable inherit = 0
    if inherit_handle then { inherit = 1 }
    let result = gowinffi.call_raw(address, [source_process, source_handle, target_process, out, desired_access, inherit, options])
    let duplicated = gowinffi.read_pointer(out, 0)
    _runtime_mem_free(out)
    if result.r1 == 0 then {
        let mutable code = result.errno
        if code == 0 then { code = 6 }
        return Result.error(problem: gowinffi.win_error_code(code))
    }
    return Result.ok(value: duplicated)
}

function gosyswin_get_long_path_name(path: string) -> Result<string, Error> {
    let found = gowinffi.api("kernel32.dll", "GetLongPathNameW")
    let mutable address = 0
    when found is {
        Result.ok(value: proc) => { address = proc }
        Result.error(problem: e) => { return Result.error(problem: e) }
    }
    let path_ptr = gowinffi.alloc_wstr(path)
    let capacity = 32768
    let buffer = _runtime_mem_alloc(capacity * 2 + 2)
    let result = gowinffi.call_raw(address, [path_ptr, buffer, capacity])
    let count = result.r1 & 4294967295
    let mutable text = ""
    if result.r1 != 0 then {
        text = gowinffi.read_utf16(buffer, count)
    }
    _runtime_mem_free(path_ptr)
    _runtime_mem_free(buffer)
    if result.r1 == 0 then {
        let mutable code = result.errno
        if code == 0 then { code = 1 }
        return Result.error(problem: gowinffi.win_error_code(code))
    }
    return Result.ok(value: text)
}

function gosyswin_get_short_path_name(long_path: string) -> Result<string, Error> {
    let found = gowinffi.api("kernel32.dll", "GetShortPathNameW")
    let mutable address = 0
    when found is {
        Result.ok(value: proc) => { address = proc }
        Result.error(problem: e) => { return Result.error(problem: e) }
    }
    let path_ptr = gowinffi.alloc_wstr(long_path)
    let capacity = 32768
    let buffer = _runtime_mem_alloc(capacity * 2 + 2)
    let result = gowinffi.call_raw(address, [path_ptr, buffer, capacity])
    let count = result.r1 & 4294967295
    let mutable text = ""
    if result.r1 != 0 then {
        text = gowinffi.read_utf16(buffer, count)
    }
    _runtime_mem_free(path_ptr)
    _runtime_mem_free(buffer)
    if result.r1 == 0 then {
        let mutable code = result.errno
        if code == 0 then { code = 1 }
        return Result.error(problem: gowinffi.win_error_code(code))
    }
    return Result.ok(value: text)
}

function gosyswin_parse_find_data(buffer: integer) -> GowinFindData {
    return GowinFindData(
        fileattributes: gowinffi.read_u32(buffer, 0),
        creationtime: gowinffi.read_filetime(buffer, 4),
        lastaccesstime: gowinffi.read_filetime(buffer, 12),
        lastwritetime: gowinffi.read_filetime(buffer, 20),
        filesizehigh: gowinffi.read_u32(buffer, 28),
        filesizelow: gowinffi.read_u32(buffer, 32),
        reserved0: gowinffi.read_u32(buffer, 36),
        reserved1: gowinffi.read_u32(buffer, 40),
        file_name: gowinffi.read_wstr(buffer + 44),
        alternate_file_name: gowinffi.read_wstr(buffer + 564))
}

function gosyswin_find_first_file(name: string) -> Result<GowinFindFirstResult, Error> {
    let found = gowinffi.api("kernel32.dll", "FindFirstFileW")
    let mutable address = 0
    when found is {
        Result.ok(value: proc) => { address = proc }
        Result.error(problem: e) => { return Result.error(problem: e) }
    }
    let pattern_ptr = gowinffi.alloc_wstr(name)
    let buffer = _runtime_mem_alloc(592)
    let result = gowinffi.call_raw(address, [pattern_ptr, buffer])
    _runtime_mem_free(pattern_ptr)
    let handle = result.r1
    if handle == -1 or handle == 0 then {
        let mutable code = result.errno
        _runtime_mem_free(buffer)
        if code == 0 then { code = 2 }
        return Result.error(problem: gowinffi.win_error_code(code))
    }
    let data = gosyswin_parse_find_data(buffer)
    _runtime_mem_free(buffer)
    return Result.ok(value: GowinFindFirstResult(handle: handle, data: data))
}

function gosyswin_find_next_file(handle: integer) -> Result<GowinFindData, Error> {
    let found = gowinffi.api("kernel32.dll", "FindNextFileW")
    let mutable address = 0
    when found is {
        Result.ok(value: proc) => { address = proc }
        Result.error(problem: e) => { return Result.error(problem: e) }
    }
    let buffer = _runtime_mem_alloc(592)
    let result = gowinffi.call_raw(address, [handle, buffer])
    if result.r1 == 0 then {
        let mutable code = result.errno
        _runtime_mem_free(buffer)
        if code == 0 then { code = 18 }
        return Result.error(problem: gowinffi.win_error_code(code))
    }
    let data = gosyswin_parse_find_data(buffer)
    _runtime_mem_free(buffer)
    return Result.ok(value: data)
}

function gosyswin_find_close(handle: integer) -> Result<unit, Error> {
    let found = gowinffi.api("kernel32.dll", "FindClose")
    let mutable address = 0
    when found is {
        Result.ok(value: proc) => { address = proc }
        Result.error(problem: e) => { return Result.error(problem: e) }
    }
    let result = gowinffi.call_raw(address, [handle])
    if result.r1 != 0 then { return Result.ok(value: ()) }
    let mutable code = result.errno
    if code == 0 then { code = 6 }
    return Result.error(problem: gowinffi.win_error_code(code))
}

function gosyswin_read_directory_changes(handle: integer, buf: Bytes, watch_subtree: boolean, mask: integer, overlapped: integer, completion_routine: integer) -> Result<integer, Error> {
    let found = gowinffi.api("kernel32.dll", "ReadDirectoryChangesW")
    let mutable address = 0
    when found is {
        Result.ok(value: proc) => { address = proc }
        Result.error(problem: e) => { return Result.error(problem: e) }
    }
    let length = bytes.length(buf)
    let mutable buffer_size = 1
    if length > 0 then { buffer_size = length }
    let buffer = _runtime_mem_alloc(buffer_size)
    let returned_ptr = _runtime_mem_alloc(4)
    gowinffi.write_u32(returned_ptr, 0, 0)
    let mutable subtree = 0
    if watch_subtree then { subtree = 1 }
    let result = gowinffi.call_raw(address, [handle, buffer, length, subtree, mask, returned_ptr, overlapped, completion_routine])
    let returned = gowinffi.read_u32(returned_ptr, 0)
    _runtime_mem_free(returned_ptr)
    if result.r1 == 0 then {
        let mutable code = result.errno
        _runtime_mem_free(buffer)
        if code == 0 then { code = 1 }
        return Result.error(problem: gowinffi.win_error_code(code))
    }
    let data = gowinffi.read_bytes(buffer, returned)
    bytes.clear(buf)
    bytes.append_bytes(buf, data)
    _runtime_mem_free(buffer)
    return Result.ok(value: returned)
}

// ---- file mappings and virtual memory --------------------------------------

function gosyswin_create_file_mapping(fhandle: integer, protection: integer, max_size_high: integer, max_size_low: integer, name: string) -> Result<integer, Error> {
    let found = gowinffi.api("kernel32.dll", "CreateFileMappingW")
    let mutable address = 0
    when found is {
        Result.ok(value: proc) => { address = proc }
        Result.error(problem: e) => { return Result.error(problem: e) }
    }
    let mutable name_ptr = 0
    if name.length() > 0 then { name_ptr = gowinffi.alloc_wstr(name) }
    let result = gowinffi.call_raw(address, [fhandle, 0, protection, max_size_high, max_size_low, name_ptr])
    if name_ptr != 0 then { _runtime_mem_free(name_ptr) }
    if result.r1 == 0 then {
        let mutable code = result.errno
        if code == 0 then { code = 6 }
        return Result.error(problem: gowinffi.win_error_code(code))
    }
    return Result.ok(value: result.r1)
}

function gosyswin_map_view_of_file(handle: integer, access: integer, offset_high: integer, offset_low: integer, length: integer) -> Result<integer, Error> {
    let found = gowinffi.api("kernel32.dll", "MapViewOfFile")
    let mutable address = 0
    when found is {
        Result.ok(value: proc) => { address = proc }
        Result.error(problem: e) => { return Result.error(problem: e) }
    }
    let result = gowinffi.call_raw(address, [handle, access, offset_high, offset_low, length])
    if result.r1 == 0 then {
        let mutable code = result.errno
        if code == 0 then { code = 6 }
        return Result.error(problem: gowinffi.win_error_code(code))
    }
    return Result.ok(value: result.r1)
}

function gosyswin_unmap_view_of_file(address_value: integer) -> Result<unit, Error> {
    let found = gowinffi.api("kernel32.dll", "UnmapViewOfFile")
    let mutable address = 0
    when found is {
        Result.ok(value: proc) => { address = proc }
        Result.error(problem: e) => { return Result.error(problem: e) }
    }
    let result = gowinffi.call_raw(address, [address_value])
    if result.r1 != 0 then { return Result.ok(value: ()) }
    let mutable code = result.errno
    if code == 0 then { code = 6 }
    return Result.error(problem: gowinffi.win_error_code(code))
}

function gosyswin_flush_view_of_file(address_value: integer, length: integer) -> Result<unit, Error> {
    let found = gowinffi.api("kernel32.dll", "FlushViewOfFile")
    let mutable address = 0
    when found is {
        Result.ok(value: proc) => { address = proc }
        Result.error(problem: e) => { return Result.error(problem: e) }
    }
    let result = gowinffi.call_raw(address, [address_value, length])
    if result.r1 != 0 then { return Result.ok(value: ()) }
    let mutable code = result.errno
    if code == 0 then { code = 6 }
    return Result.error(problem: gowinffi.win_error_code(code))
}

function gosyswin_virtual_lock(address_value: integer, length: integer) -> Result<unit, Error> {
    let found = gowinffi.api("kernel32.dll", "VirtualLock")
    let mutable address = 0
    when found is {
        Result.ok(value: proc) => { address = proc }
        Result.error(problem: e) => { return Result.error(problem: e) }
    }
    let result = gowinffi.call_raw(address, [address_value, length])
    if result.r1 != 0 then { return Result.ok(value: ()) }
    let mutable code = result.errno
    if code == 0 then { code = 6 }
    return Result.error(problem: gowinffi.win_error_code(code))
}

function gosyswin_virtual_unlock(address_value: integer, length: integer) -> Result<unit, Error> {
    let found = gowinffi.api("kernel32.dll", "VirtualUnlock")
    let mutable address = 0
    when found is {
        Result.ok(value: proc) => { address = proc }
        Result.error(problem: e) => { return Result.error(problem: e) }
    }
    let result = gowinffi.call_raw(address, [address_value, length])
    if result.r1 != 0 then { return Result.ok(value: ()) }
    let mutable code = result.errno
    if code == 0 then { code = 6 }
    return Result.error(problem: gowinffi.win_error_code(code))
}

// ---- processes -------------------------------------------------------------

function gosyswin_open_process(desired_access: integer, inherit_handle: boolean, process_id: integer) -> Result<integer, Error> {
    let found = gowinffi.api("kernel32.dll", "OpenProcess")
    let mutable address = 0
    when found is {
        Result.ok(value: proc) => { address = proc }
        Result.error(problem: e) => { return Result.error(problem: e) }
    }
    let mutable inherit = 0
    if inherit_handle then { inherit = 1 }
    let result = gowinffi.call_raw(address, [desired_access, inherit, process_id])
    if result.r1 == 0 then {
        let mutable code = result.errno
        if code == 0 then { code = 6 }
        return Result.error(problem: gowinffi.win_error_code(code))
    }
    return Result.ok(value: result.r1)
}

function gosyswin_get_exit_code_process(handle: integer) -> Result<integer, Error> {
    let found = gowinffi.api("kernel32.dll", "GetExitCodeProcess")
    let mutable address = 0
    when found is {
        Result.ok(value: proc) => { address = proc }
        Result.error(problem: e) => { return Result.error(problem: e) }
    }
    let out = _runtime_mem_alloc(4)
    let result = gowinffi.call_raw(address, [handle, out])
    let mutable code = gowinffi.read_u32(out, 0)
    _runtime_mem_free(out)
    if result.r1 == 0 then {
        let mutable err = result.errno
        if err == 0 then { err = 6 }
        return Result.error(problem: gowinffi.win_error_code(err))
    }
    return Result.ok(value: code)
}

function gosyswin_get_process_times(handle: integer) -> Result<GowinProcessTimes, Error> {
    let found = gowinffi.api("kernel32.dll", "GetProcessTimes")
    let mutable address = 0
    when found is {
        Result.ok(value: proc) => { address = proc }
        Result.error(problem: e) => { return Result.error(problem: e) }
    }
    let buffer = _runtime_mem_alloc(32)
    let result = gowinffi.call_raw(address, [handle, buffer, buffer + 8, buffer + 16, buffer + 24])
    if result.r1 == 0 then {
        let mutable code = result.errno
        _runtime_mem_free(buffer)
        if code == 0 then { code = 6 }
        return Result.error(problem: gowinffi.win_error_code(code))
    }
    let times = GowinProcessTimes(
        creationtime: gowinffi.read_filetime(buffer, 0),
        exittime: gowinffi.read_filetime(buffer, 8),
        kerneltime: gowinffi.read_filetime(buffer, 16),
        usertime: gowinffi.read_filetime(buffer, 24))
    _runtime_mem_free(buffer)
    return Result.ok(value: times)
}

function gosyswin_wait_for_single_object(handle: integer, wait_milliseconds: integer) -> Result<integer, Error> {
    let found = gowinffi.api("kernel32.dll", "WaitForSingleObject")
    let mutable address = 0
    when found is {
        Result.ok(value: proc) => { address = proc }
        Result.error(problem: e) => { return Result.error(problem: e) }
    }
    let result = gowinffi.call_raw(address, [handle, wait_milliseconds])
    let mutable code = result.r1 & 4294967295
    if code == 4294967295 then {
        let mutable err = result.errno
        if err == 0 then { err = 6 }
        return Result.error(problem: gowinffi.win_error_code(err))
    }
    return Result.ok(value: code)
}

function gosyswin_startup_info_buffer(info: StartupInfo) -> integer {
    let buffer = _runtime_mem_alloc(104)
    let mutable cb = info.cb
    if cb == 0 then { cb = 104 }
    gowinffi.write_u32(buffer, 0, cb)
    gowinffi.write_pointer(buffer, 16, info.desktop)
    gowinffi.write_pointer(buffer, 24, info.title)
    gowinffi.write_u32(buffer, 32, info.x)
    gowinffi.write_u32(buffer, 36, info.y)
    gowinffi.write_u32(buffer, 40, info.xsize)
    gowinffi.write_u32(buffer, 44, info.ysize)
    gowinffi.write_u32(buffer, 48, info.xcountchars)
    gowinffi.write_u32(buffer, 52, info.ycountchars)
    gowinffi.write_u32(buffer, 56, info.fillattribute)
    gowinffi.write_u32(buffer, 60, info.flags)
    gowinffi.write_u16(buffer, 64, info.showwindow)
    gowinffi.write_pointer(buffer, 80, info.stdinput)
    gowinffi.write_pointer(buffer, 88, info.stdoutput)
    gowinffi.write_pointer(buffer, 96, info.stderr)
    return buffer
}

function gosyswin_env_block_buffer(env: [string]) -> Result<(integer, integer), Error> {
    if env.length() == 0 then {
        return Result.ok(value: (0, 0))
    }
    let mutable units = 1
    let mutable i = 0
    while i < env.length() {
        units += gowinffi.utf16_units(env[i]) + 1
        i += 1
    }
    let total = units * 2
    let buffer = _runtime_mem_alloc(total)
    let mutable offset = 0
    i = 0
    while i < env.length() {
        let encoded = utf8.utf16_le_encode(env[i])
        _runtime_mem_write(buffer + offset, encoded)
        offset += bytes.length(encoded)
        gowinffi.write_u16(buffer, offset, 0)
        offset += 2
        i += 1
    }
    gowinffi.write_u16(buffer, offset, 0)
    return Result.ok(value: (buffer, total))
}

function gosyswin_create_process_as_user(token: integer, app_name: string, command_line: string, inherit_handles: boolean, creation_flags: integer, env: [string], current_dir: string, startup_info: Option<StartupInfo>) -> Result<ProcessInformation, Error> {
    let found = gowinffi.api("advapi32.dll", "CreateProcessAsUserW")
    let mutable address = 0
    when found is {
        Result.ok(value: proc) => { address = proc }
        Result.error(problem: e) => { return Result.error(problem: e) }
    }
    let mutable app_ptr = 0
    if app_name.length() > 0 then { app_ptr = gowinffi.alloc_wstr(app_name) }
    let mutable cmd_ptr = 0
    if command_line.length() > 0 then { cmd_ptr = gowinffi.alloc_wstr(command_line) }
    let mutable dir_ptr = 0
    if current_dir.length() > 0 then { dir_ptr = gowinffi.alloc_wstr(current_dir) }
    let mutable env_ptr = 0
    let mutable env_size = 0
    when gosyswin_env_block_buffer(env) is {
        Result.ok(value: block) => {
            let (ptr, size) = block
            env_ptr = ptr
            env_size = size
        }
        Result.error(problem: e) => {
            if app_ptr != 0 then { _runtime_mem_free(app_ptr) }
            if cmd_ptr != 0 then { _runtime_mem_free(cmd_ptr) }
            if dir_ptr != 0 then { _runtime_mem_free(dir_ptr) }
            return Result.error(problem: e)
        }
    }
    let mutable startup_ptr = 0
    when startup_info is {
        Option.some(value: info) => { startup_ptr = gosyswin_startup_info_buffer(info) }
        Option.none => { startup_ptr = _runtime_mem_alloc(104); gowinffi.write_u32(startup_ptr, 0, 104) }
    }
    let out = _runtime_mem_alloc(24)
    let mutable inherit = 0
    if inherit_handles then { inherit = 1 }
    let result = gowinffi.call_raw(address, [token, app_ptr, cmd_ptr, 0, 0, inherit, creation_flags, env_ptr, dir_ptr, startup_ptr, out])
    let info = ProcessInformation(
        process: gowinffi.read_pointer(out, 0),
        thread: gowinffi.read_pointer(out, 8),
        processid: gowinffi.read_u32(out, 16),
        threadid: gowinffi.read_u32(out, 20))
    _runtime_mem_free(out)
    _runtime_mem_free(startup_ptr)
    if env_ptr != 0 then { _runtime_mem_free(env_ptr) }
    if app_ptr != 0 then { _runtime_mem_free(app_ptr) }
    if cmd_ptr != 0 then { _runtime_mem_free(cmd_ptr) }
    if dir_ptr != 0 then { _runtime_mem_free(dir_ptr) }
    if result.r1 == 0 then {
        let mutable code = result.errno
        if code == 0 then { code = 1 }
        return Result.error(problem: gowinffi.win_error_code(code))
    }
    return Result.ok(value: info)
}

function gosyswin_create_toolhelp32_snapshot(flags: integer, process_id: integer) -> Result<integer, Error> {
    let found = gowinffi.api("kernel32.dll", "CreateToolhelp32Snapshot")
    let mutable address = 0
    when found is {
        Result.ok(value: proc) => { address = proc }
        Result.error(problem: e) => { return Result.error(problem: e) }
    }
    let result = gowinffi.call_raw(address, [flags, process_id])
    if result.r1 == -1 or result.r1 == 0 then {
        let mutable code = result.errno
        if code == 0 then { code = 6 }
        return Result.error(problem: gowinffi.win_error_code(code))
    }
    return Result.ok(value: result.r1)
}

function gosyswin_parse_process_entry(buffer: integer) -> GowinProcessEntry32 {
    return GowinProcessEntry32(
        size: gowinffi.read_u32(buffer, 0),
        usage: gowinffi.read_u32(buffer, 4),
        processid: gowinffi.read_u32(buffer, 8),
        defaultheapid: gowinffi.read_pointer(buffer, 16),
        moduleid: gowinffi.read_u32(buffer, 24),
        threads: gowinffi.read_u32(buffer, 28),
        parentprocessid: gowinffi.read_u32(buffer, 32),
        priclassbase: gowinffi.read_i32(buffer, 36),
        flags: gowinffi.read_u32(buffer, 40),
        exefile: gowinffi.read_wstr(buffer + 44))
}

function gosyswin_process32_first(snapshot: integer) -> Result<GowinProcessEntry32, Error> {
    let found = gowinffi.api("kernel32.dll", "Process32FirstW")
    let mutable address = 0
    when found is {
        Result.ok(value: proc) => { address = proc }
        Result.error(problem: e) => { return Result.error(problem: e) }
    }
    let buffer = _runtime_mem_alloc(568)
    gowinffi.write_u32(buffer, 0, 568)
    let result = gowinffi.call_raw(address, [snapshot, buffer])
    if result.r1 == 0 then {
        let mutable code = result.errno
        _runtime_mem_free(buffer)
        if code == 0 then { code = 6 }
        return Result.error(problem: gowinffi.win_error_code(code))
    }
    let entry = gosyswin_parse_process_entry(buffer)
    _runtime_mem_free(buffer)
    return Result.ok(value: entry)
}

function gosyswin_process32_next(snapshot: integer) -> Result<GowinProcessEntry32, Error> {
    let found = gowinffi.api("kernel32.dll", "Process32NextW")
    let mutable address = 0
    when found is {
        Result.ok(value: proc) => { address = proc }
        Result.error(problem: e) => { return Result.error(problem: e) }
    }
    let buffer = _runtime_mem_alloc(568)
    gowinffi.write_u32(buffer, 0, 568)
    let result = gowinffi.call_raw(address, [snapshot, buffer])
    if result.r1 == 0 then {
        let mutable code = result.errno
        _runtime_mem_free(buffer)
        if code == 0 then { code = 18 }
        return Result.error(problem: gowinffi.win_error_code(code))
    }
    let entry = gosyswin_parse_process_entry(buffer)
    _runtime_mem_free(buffer)
    return Result.ok(value: entry)
}

function gosyswin_exec(argv0: string, argv: [string], envv: [string]) -> Result<unit, Error> {
    return Result.error(problem: errors.new(
        kind: ErrorKind.unsupported,
        message: "exec is not supported on Windows",
        code: SYSCALL_EWINDOWS))
}

function gosyswin_set_nonblock(fd: integer, nonblocking: boolean) -> Result<unit, Error> {
    return Result.ok(value: ())
}

// ---- I/O completion ports and device control -------------------------------

function gosyswin_create_io_completion_port(file_handle: integer, existing_port: integer, completion_key: integer, thread_count: integer) -> Result<integer, Error> {
    let found = gowinffi.api("kernel32.dll", "CreateIoCompletionPort")
    let mutable address = 0
    when found is {
        Result.ok(value: proc) => { address = proc }
        Result.error(problem: e) => { return Result.error(problem: e) }
    }
    let result = gowinffi.call_raw(address, [file_handle, existing_port, completion_key, thread_count])
    if result.r1 == 0 then {
        let mutable code = result.errno
        if code == 0 then { code = 6 }
        return Result.error(problem: gowinffi.win_error_code(code))
    }
    return Result.ok(value: result.r1)
}

function gosyswin_get_queued_completion_status(cphandle: integer, timeout_ms: integer) -> Result<GowinQueuedCompletionStatus, Error> {
    let found = gowinffi.api("kernel32.dll", "GetQueuedCompletionStatus")
    let mutable address = 0
    when found is {
        Result.ok(value: proc) => { address = proc }
        Result.error(problem: e) => { return Result.error(problem: e) }
    }
    let qty_ptr = _runtime_mem_alloc(4)
    let key_ptr = _runtime_mem_alloc(8)
    let ov_ptr = _runtime_mem_alloc(8)
    gowinffi.write_u32(qty_ptr, 0, 0)
    gowinffi.write_u64(key_ptr, 0, 0)
    gowinffi.write_u64(ov_ptr, 0, 0)
    let result = gowinffi.call_raw(address, [cphandle, qty_ptr, key_ptr, ov_ptr, timeout_ms])
    let qty = gowinffi.read_u32(qty_ptr, 0)
    let key = gowinffi.read_pointer(key_ptr, 0)
    let overlapped = gowinffi.read_pointer(ov_ptr, 0)
    _runtime_mem_free(qty_ptr)
    _runtime_mem_free(key_ptr)
    _runtime_mem_free(ov_ptr)
    if result.r1 == 0 then {
        let mutable code = result.errno
        if code == 0 then { code = 6 }
        return Result.error(problem: gowinffi.win_error_code(code))
    }
    return Result.ok(value: GowinQueuedCompletionStatus(
        bytes_transferred: qty,
        completion_key: key,
        overlapped: overlapped))
}

function gosyswin_post_queued_completion_status(cphandle: integer, bytes: integer, completion_key: integer, overlapped: integer) -> Result<unit, Error> {
    let found = gowinffi.api("kernel32.dll", "PostQueuedCompletionStatus")
    let mutable address = 0
    when found is {
        Result.ok(value: proc) => { address = proc }
        Result.error(problem: e) => { return Result.error(problem: e) }
    }
    let result = gowinffi.call_raw(address, [cphandle, bytes, completion_key, overlapped])
    if result.r1 != 0 then { return Result.ok(value: ()) }
    let mutable code = result.errno
    if code == 0 then { code = 6 }
    return Result.error(problem: gowinffi.win_error_code(code))
}

function gosyswin_cancel_io(handle: integer) -> Result<unit, Error> {
    let found = gowinffi.api("kernel32.dll", "CancelIo")
    let mutable address = 0
    when found is {
        Result.ok(value: proc) => { address = proc }
        Result.error(problem: e) => { return Result.error(problem: e) }
    }
    let result = gowinffi.call_raw(address, [handle])
    if result.r1 != 0 then { return Result.ok(value: ()) }
    let mutable code = result.errno
    if code == 0 then { code = 6 }
    return Result.error(problem: gowinffi.win_error_code(code))
}

function gosyswin_cancel_io_ex(handle: integer, overlapped: integer) -> Result<unit, Error> {
    when gowinffi.load_cancel_io_ex() is {
        Result.ok(value: _) => { }
        Result.error(problem: e) => { return Result.error(problem: e) }
    }
    let address = gowinffi.cancel_io_ex_address()
    let result = gowinffi.call_raw(address, [handle, overlapped])
    if result.r1 != 0 then { return Result.ok(value: ()) }
    let mutable code = result.errno
    if code == 0 then { code = 6 }
    return Result.error(problem: gowinffi.win_error_code(code))
}

function gosyswin_device_io_control(handle: integer, io_control_code: integer, input: Bytes, output_size: integer, overlapped: integer) -> Result<Bytes, Error> {
    let found = gowinffi.api("kernel32.dll", "DeviceIoControl")
    let mutable address = 0
    when found is {
        Result.ok(value: proc) => { address = proc }
        Result.error(problem: e) => { return Result.error(problem: e) }
    }
    let input_size = bytes.length(input)
    let mutable input_ptr = 0
    if input_size > 0 then { input_ptr = _runtime_mem_alloc(input_size) }
    if input_ptr != 0 then { _runtime_mem_write(input_ptr, input) }
    let mutable output_ptr = 0
    if output_size > 0 then { output_ptr = _runtime_mem_alloc(output_size) }
    let returned_ptr = _runtime_mem_alloc(4)
    gowinffi.write_u32(returned_ptr, 0, 0)
    let result = gowinffi.call_raw(address, [handle, io_control_code, input_ptr, input_size, output_ptr, output_size, returned_ptr, overlapped])
    let returned = gowinffi.read_u32(returned_ptr, 0)
    let mutable data = bytes.new()
    if result.r1 != 0 and returned > 0 then {
        data = gowinffi.read_bytes(output_ptr, returned)
    }
    _runtime_mem_free(returned_ptr)
    if input_ptr != 0 then { _runtime_mem_free(input_ptr) }
    if output_ptr != 0 then { _runtime_mem_free(output_ptr) }
    if result.r1 == 0 then {
        let mutable code = result.errno
        if code == 0 then { code = 6 }
        return Result.error(problem: gowinffi.win_error_code(code))
    }
    return Result.ok(value: data)
}

function gosyswin_set_file_completion_notification_modes(handle: integer, flags: integer) -> Result<unit, Error> {
    when gowinffi.load_set_file_completion_notification_modes() is {
        Result.ok(value: _) => { }
        Result.error(problem: e) => { return Result.error(problem: e) }
    }
    let address = gowinffi.set_file_completion_address()
    let result = gowinffi.call_raw(address, [handle, flags])
    if result.r1 != 0 then { return Result.ok(value: ()) }
    let mutable code = result.errno
    if code == 0 then { code = 6 }
    return Result.error(problem: gowinffi.win_error_code(code))
}
