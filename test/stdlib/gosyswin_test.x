// Windows syscall compatibility layer tests: gowinffi, gosyswin, gosyswin2,
// gowinnet.  Exercises real Win32/FFI behavior with temporary files, sockets,
// processes, SIDs, tokens, registry keys, certificate stores and DNS helpers.

import bytes
import errors
import filesystem
import format
import gosyswin
import gosyswin2
import gowinffi
import gowinnet
import os
import strings
import syscall
import testing
import utf8

// ---- helpers ---------------------------------------------------------------

function open_file_w(path: string, access: integer, share: integer, disposition: integer, flags: integer) -> integer {
    let found = gowinffi.api("kernel32.dll", "CreateFileW")
    let mutable address = 0
    when found is {
        Result.ok(value: proc) => { address = proc }
        Result.error(problem: e) => { testing.fail("CreateFileW lookup: " + e.message) }
    }
    let path_ptr = gowinffi.alloc_wstr(path)
    let result = gowinffi.call_raw(address, [path_ptr, access, share, 0, disposition, flags, 0])
    _runtime_mem_free(path_ptr)
    if result.r1 == -1 then {
        testing.fail("CreateFileW failed for " + path + ": " + format.integer(result.errno))
        return 0
    }
    return result.r1
}

function expect_unit(result: Result<unit, Error>, label: string) {
    when result is {
        Result.ok(value: _) => { }
        Result.error(problem: e) => { testing.fail(label + ": " + e.message) }
    }
    return
}

function expect_ok_int(result: Result<integer, Error>, label: string) -> integer {
    when result is {
        Result.ok(value: v) => { return v }
        Result.error(problem: e) => { testing.fail(label + ": " + e.message) }
    }
    return 0
}

function expect_ok_string(result: Result<string, Error>, label: string) -> string {
    when result is {
        Result.ok(value: v) => { return v }
        Result.error(problem: e) => { testing.fail(label + ": " + e.message) }
    }
    return ""
}

function expect_error_int(result: Result<integer, Error>, label: string) {
    when result is {
        Result.ok(value: v) => { testing.fail(label + ": expected error, got " + format.integer(v)) }
        Result.error(problem: e) => { testing.is_true(e.code > 0, label + ": error must have a code") }
    }
    return
}

function expect_error_unit(result: Result<unit, Error>, label: string) {
    when result is {
        Result.ok(value: _) => { testing.fail(label + ": expected error") }
        Result.error(problem: e) => { testing.is_true(e.code > 0, label + ": error must have a code") }
    }
    return
}

function append_u32_le(data: Bytes, value: integer) {
    bytes.append(data, value & 255)
    bytes.append(data, (value >> 8) & 255)
    bytes.append(data, (value >> 16) & 255)
    bytes.append(data, (value >> 24) & 255)
}

function raw_sockaddr_data_inet4(port: integer, b0: integer, b1: integer, b2: integer, b3: integer) -> Bytes {
    let data = bytes.new(14)
    bytes.append(data, (port >> 8) & 255)
    bytes.append(data, port & 255)
    bytes.append(data, b0)
    bytes.append(data, b1)
    bytes.append(data, b2)
    bytes.append(data, b3)
    let mutable i = 0
    while i < 8 {
        bytes.append(data, 0)
        i += 1
    }
    return data
}

function test_ffi() {
    // LastError / FormatMessage / LocalFree.
    gowinffi.set_last_error(0)
    when gowinffi.last_error() is {
        Result.ok(value: _) => { }
        Result.error(problem: e) => { testing.fail("GetLastError(0): " + e.message) }
    }
    gowinffi.set_last_error(2)
    when gowinffi.last_error() is {
        Result.ok(value: _) => { testing.fail("GetLastError(2) should fail") }
        Result.error(problem: e) => {
            testing.equal(e.code, 2, "GetLastError code")
            testing.is_true(e.message.length() > 0, "GetLastError message")
        }
    }
    let message_buffer = bytes.new()
    when gowinffi.format_message(0x1000, 0, 2, 0, message_buffer, 0) is {
        Result.ok(value: text) => {
            testing.is_true(text.length() > 0, "FormatMessage text")
            testing.is_true(bytes.length(message_buffer) > 0, "FormatMessage filled buffer")
        }
        Result.error(problem: e) => { testing.fail("FormatMessage: " + e.message) }
    }
    let bad_buffer = bytes.new()
    when gowinffi.format_message(0, 0, 2, 0, bad_buffer, 0) is {
        Result.ok(value: _) => { testing.fail("FormatMessage with no source flags expected failure") }
        Result.error(problem: e) => { testing.is_true(e.code > 0) }
    }
    when gowinffi.local_free(0) is {
        Result.ok(value: _) => { }
        Result.error(problem: e) => { testing.fail("LocalFree(0): " + e.message) }
    }
    // Allocate a real FormatMessageW buffer and free it with LocalFree.
    let fmt = gowinffi.api("kernel32.dll", "FormatMessageW")
    when fmt is {
        Result.ok(value: address) => {
            let out = _runtime_mem_alloc(8)
            gowinffi.write_u64(out, 0, 0)
            let result = gowinffi.call_raw(address, [0x1100, 0, 2, 0, out, 0, 0])
            let allocated = gowinffi.read_pointer(out, 0)
            _runtime_mem_free(out)
            testing.is_true(result.r1 != 0 and allocated != 0, "FormatMessageW allocate")
            when gowinffi.local_free(allocated) is {
                Result.ok(value: _) => { }
                Result.error(problem: e) => { testing.fail("LocalFree(FormatMessage): " + e.message) }
            }
        }
        Result.error(problem: e) => { testing.fail("FormatMessageW lookup: " + e.message) }
    }

    // Proc.Call / LazyProc.Call / Syscall* wrappers.
    let pid = os.process_id()
    let pid_proc = gowinffi.api("kernel32.dll", "GetCurrentProcessId")
    let mutable pid_address = 0
    when pid_proc is {
        Result.ok(value: address) => { pid_address = address }
        Result.error(problem: e) => { testing.fail("GetCurrentProcessId lookup: " + e.message) }
    }
    let r = gowinffi.syscall(pid_address, 0, 0, 0, 0)
    testing.equal(r.r1, pid, "Syscall(GetCurrentProcessId)")
    let rn = gowinffi.syscall_n(pid_address, [])
    testing.equal(rn.r1, pid, "SyscallN(GetCurrentProcessId)")
    let r6 = gowinffi.syscall6(pid_address, 0, 0, 0, 0, 0, 0, 0)
    testing.equal(r6.r1, pid, "Syscall6")
    let r9 = gowinffi.syscall9(pid_address, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0)
    testing.equal(r9.r1, pid, "Syscall9")
    let r12 = gowinffi.syscall12(pid_address, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0)
    testing.equal(r12.r1, pid, "Syscall12")
    let r15 = gowinffi.syscall15(pid_address, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0)
    testing.equal(r15.r1, pid, "Syscall15")
    let r18 = gowinffi.syscall18(pid_address, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0)
    testing.equal(r18.r1, pid, "Syscall18")
    let r_extra = gowinffi.syscall_n(pid_address, [1, 2, 3, 4, 5, 6, 7, 8, 9, 10, 11, 12, 13, 14, 15, 16, 17, 18])
    testing.equal(r_extra.r1, pid, "SyscallN with 18 args")
    let r_too_many = gowinffi.syscall_n(pid_address, [1, 2, 3, 4, 5, 6, 7, 8, 9, 10, 11, 12, 13, 14, 15, 16, 17, 18, 19])
    testing.equal(r_too_many.errno, 87, "SyscallN > 18 args")

    let dll = expect_ok_int(gowinffi.library("kernel32.dll"), "library kernel32")
    testing.is_true(dll != 0)
    let proc = Proc(dll: dll, name: "GetCurrentProcessId")
    testing.equal(gowinffi.proc_call(proc, []).r1, pid, "Proc.Call")
    let empty_proc = Proc(dll: 0, name: "GetCurrentProcessId")
    testing.equal(gowinffi.proc_call(empty_proc, []).errno, 6, "Proc.Call with nil dll")

    let mutable lazy = LazyProc(name: "GetCurrentProcessId", dll_name: "kernel32.dll", handle: 0, address: 0, resolved: false)
    testing.equal(gowinffi.lazy_proc_call(lazy, []).r1, pid, "LazyProc.Call")
    testing.is_true(lazy.resolved, "LazyProc resolved")
    testing.is_true(lazy.address != 0, "LazyProc address")

    // Callbacks (stdcall-compatible and cdecl).
    let callback = gowinffi.new_callback(function(a: integer, b: integer, c: integer, d: integer) -> integer {
        return a + b + c + d
    })
    when callback is {
        Result.ok(value: address) => {
            testing.is_true(address != 0)
            testing.equal(gowinffi.call_raw(address, [1, 2, 3, 4]).r1, 10, "NewCallback call")
            expect_unit(gowinffi.callback_release(address), "callback release")
        }
        Result.error(problem: e) => { testing.fail("NewCallback: " + e.message) }
    }
    let cdecl = gowinffi.new_callback_cdecl(function(a: integer, b: integer, c: integer, d: integer) -> integer {
        return a * 1000 + b * 100 + c * 10 + d
    })
    when cdecl is {
        Result.ok(value: address) => {
            testing.is_true(address != 0)
            testing.equal(gowinffi.call_raw(address, [1, 2, 3, 4]).r1, 1234, "NewCallbackCDecl call")
            expect_unit(gowinffi.callback_release(address), "cdecl callback release")
        }
        Result.error(problem: e) => { testing.fail("NewCallbackCDecl: " + e.message) }
    }

    // Dynamic loader helpers.
    expect_unit(gowinffi.load_cancel_io_ex(), "LoadCancelIoEx")
    testing.is_true(gowinffi.cancel_io_ex_address() != 0)
    expect_unit(gowinffi.load_set_file_completion_notification_modes(), "LoadSetFileCompletionNotificationModes")
    testing.is_true(gowinffi.set_file_completion_address() != 0)
    expect_unit(gowinffi.load_create_symbolic_link(), "LoadCreateSymbolicLink")
    testing.is_true(gowinffi.create_symbolic_link_address() != 0)
    expect_unit(gowinffi.load_get_addr_info(), "LoadGetAddrInfo")
    testing.is_true(gowinffi.get_addr_info_address() != 0)
    expect_unit(gowinffi.load_connect_ex(), "LoadConnectEx")
    testing.is_true(gowinffi.connect_ex_address() != 0)
}

function test_command_env_startup() {
    let cmdline = gosyswin.get_command_line()
    testing.is_true(cmdline.length() > 0, "GetCommandLine non-empty")

    let argv = gosyswin.command_line_to_argv("\"hello world\" foo bar")
    when argv is {
        Result.ok(value: items) => {
            testing.equal(items.length(), 3)
            testing.equal(items[0], "hello world")
            testing.equal(items[1], "foo")
            testing.equal(items[2], "bar")
        }
        Result.error(problem: e) => { testing.fail("CommandLineToArgv: " + e.message) }
    }

    let env = gosyswin.get_environment_strings()
    when env is {
        Result.ok(value: block) => {
            testing.is_true(block.entries.length() > 0, "environment entries")
            let mutable found_equals = false
            let mutable i = 0
            while i < block.entries.length() and i < 32 {
                if strings.contains(block.entries[i], "=") then { found_equals = true }
                i += 1
            }
            testing.is_true(found_equals, "environment entries contain name=value")
            expect_unit(gosyswin.free_environment_strings(block), "FreeEnvironmentStrings")
        }
        Result.error(problem: e) => { testing.fail("GetEnvironmentStrings: " + e.message) }
    }

    let version = expect_ok_int(gosyswin.get_version(), "GetVersion")
    testing.is_true(version != 0, "GetVersion non-zero")

    when gosyswin.get_startup_info() is {
        Result.ok(value: info) => {
            testing.is_true(info.cb > 0, "GetStartupInfo cb")
        }
        Result.error(problem: e) => { testing.fail("GetStartupInfo: " + e.message) }
    }

    // Console calls with an invalid handle should fail cleanly.
    expect_error_int(gosyswin.get_console_mode(0), "GetConsoleMode invalid handle")
    when gosyswin.write_console(0, "x") is {
        Result.ok(value: _) => { testing.fail("WriteConsole invalid handle should fail") }
        Result.error(problem: e) => { testing.is_true(e.code > 0) }
    }
    when gosyswin.read_console(0, 16) is {
        Result.ok(value: _) => { testing.fail("ReadConsole invalid handle should fail") }
        Result.error(problem: e) => { testing.is_true(e.code > 0) }
    }
    when gosyswin.read_console(0, 0) is {
        Result.ok(value: _) => { testing.fail("ReadConsole(0) should fail") }
        Result.error(problem: e) => { testing.equal(e.code, 87) }
    }
}

function test_files_processes_iocp() {
    let tmp = filesystem.temporary_directory()
    let mutable dir = ""
    when tmp is {
        Result.ok(value: d) => { dir = d }
        Result.error(problem: e) => { testing.fail("temporary_directory: " + e.message) }
    }
    let file1 = dir + "\\alpha.txt"
    let file2 = dir + "\\beta.txt"
    expect_unit(filesystem.write_text(file1, "hello gosyswin"), "write alpha")
    expect_unit(filesystem.write_text(file2, "xyz"), "write beta")

    // Path helpers.
    let long_path = expect_ok_string(gosyswin.get_long_path_name(file1), "GetLongPathName")
    testing.is_true(strings.contains(strings.to_lower(long_path), "alpha.txt"), "long path contains alpha.txt")
    let short_path = expect_ok_string(gosyswin.get_short_path_name(file1), "GetShortPathName")
    testing.is_true(short_path.length() > 0, "short path non-empty")

    // Attributes.
    expect_unit(gosyswin.set_file_attributes(file2, 1), "SetFileAttributes readonly")
    expect_unit(gosyswin.set_file_attributes(file2, 128), "SetFileAttributes normal")

    // File handles, metadata, timestamps, handle flags and duplication.
    let handle = open_file_w(file1, 3221225472, 7, 3, 128)
    testing.is_true(handle != 0 and handle != -1)
    testing.equal(expect_ok_int(gosyswin.get_file_type(handle), "GetFileType"), 1, "GetFileType disk")
    when gosyswin.get_file_information_by_handle(handle) is {
        Result.ok(value: info) => {
            testing.equal(info.filesizehigh, 0, "file size high")
            testing.equal(info.filesizelow, 14, "file size low")
            testing.is_true(info.numberoflinks >= 1, "number of links")
            testing.is_true(info.creationtime.lowdatetime != 0 or info.creationtime.highdatetime != 0, "creation time")
            expect_unit(gosyswin.set_file_time(handle, Option.some(value: info.lastwritetime), Option.none, Option.some(value: info.lastwritetime)), "SetFileTime")
        }
        Result.error(problem: e) => { testing.fail("GetFileInformationByHandle: " + e.message) }
    }
    expect_unit(gosyswin.set_handle_information(handle, 1, 1), "SetHandleInformation inherit")
    expect_unit(gosyswin.set_handle_information(handle, 1, 0), "SetHandleInformation no-inherit")
    gosyswin.close_on_exec(handle)
    let duplicated = expect_ok_int(gosyswin.duplicate_handle(-1, handle, -1, 0, false, 0), "DuplicateHandle")
    testing.is_true(duplicated != 0 and duplicated != handle, "DuplicateHandle new handle")
    expect_unit(gosyswin.close_handle(duplicated), "CloseHandle duplicated")

    // DeviceIoControl: query NTFS compression format (2 bytes) plus an error path.
    when gosyswin.device_io_control(handle, 0x0009003C, bytes.new(), 2, 0) is {
        Result.ok(value: out) => { testing.equal(bytes.length(out), 2, "FSCTL_GET_COMPRESSION output size") }
        Result.error(problem: e) => { testing.fail("DeviceIoControl FSCTL_GET_COMPRESSION: " + e.message) }
    }
    when gosyswin.device_io_control(0, 0, bytes.new(), 0, 0) is {
        Result.ok(value: _) => { testing.fail("DeviceIoControl invalid handle should fail") }
        Result.error(problem: e) => { testing.is_true(e.code > 0) }
    }

    // SetFileCompletionNotificationModes is expected to reject a non-overlapped handle.
    when gosyswin.set_file_completion_notification_modes(handle, 2) is {
        Result.ok(value: _) => { }
        Result.error(problem: e) => { testing.is_true(e.code > 0, "SetFileCompletionNotificationModes error code") }
    }
    expect_unit(gosyswin.close_handle(handle), "CloseHandle alpha")

    // FindFirstFile / FindNextFile / FindClose.
    when gosyswin.find_first_file(dir + "\\*.txt") is {
        Result.ok(value: first) => {
            testing.is_true(first.data.file_name.length() > 0, "FindFirstFile name")
            testing.is_true(first.data.file_name == "alpha.txt" or first.data.file_name == "beta.txt", "FindFirstFile expected file")
            let mutable count = 1
            let mutable keep_going = true
            while keep_going and count < 10 {
                when gosyswin.find_next_file(first.handle) is {
                    Result.ok(value: data) => {
                        testing.is_true(data.file_name.length() > 0, "FindNextFile name")
                        count += 1
                    }
                    Result.error(problem: e) => {
                        testing.equal(e.code, 18, "FindNextFile end error")
                        keep_going = false
                    }
                }
            }
            testing.equal(count, 2, "FindNextFile count")
            expect_unit(gosyswin.find_close(first.handle), "FindClose")
        }
        Result.error(problem: e) => { testing.fail("FindFirstFile: " + e.message) }
    }

    // File mapping: map, mutate, flush, unmap, verify through filesystem read.
    let rw_handle = open_file_w(file1, 3221225472, 7, 3, 128)
    let mapping = expect_ok_int(gosyswin.create_file_mapping(rw_handle, 4, 0, 0, ""), "CreateFileMapping")
    testing.is_true(mapping != 0)
    let view = expect_ok_int(gosyswin.map_view_of_file(mapping, 0xF001F, 0, 0, 0), "MapViewOfFile")
    testing.is_true(view != 0)
    let first_five = gowinffi.read_bytes(view, 5)
    testing.equal(utf8.to_valid_string(first_five), "hello", "mapped view content")
    _runtime_mem_write(view, bytes.from_string("HELLO"))
    expect_unit(gosyswin.flush_view_of_file(view, 5), "FlushViewOfFile")
    expect_unit(gosyswin.unmap_view_of_file(view), "UnmapViewOfFile")
    expect_unit(gosyswin.close_handle(mapping), "CloseHandle mapping")
    expect_unit(gosyswin.close_handle(rw_handle), "CloseHandle rw")
    when filesystem.read_text(file1) is {
        Result.ok(value: text) => { testing.equal(text, "HELLO gosyswin", "mapped file persisted") }
        Result.error(problem: e) => { testing.fail("read mapped file: " + e.message) }
    }

    // VirtualLock / VirtualUnlock.
    let locked_memory = _runtime_mem_alloc(4096)
    expect_unit(gosyswin.virtual_lock(locked_memory, 4096), "VirtualLock")
    expect_unit(gosyswin.virtual_unlock(locked_memory, 4096), "VirtualUnlock")
    _runtime_mem_free(locked_memory)

    // ReadDirectoryChangesW with overlapped structure and cancellation.
    let dir_handle = open_file_w(dir, 1, 7, 3, 0x02000000 | 0x40000000)
    let overlapped_mem = _runtime_mem_alloc(32)
    let change_buf = bytes.new()
    let mutable k = 0
    while k < 64 {
        bytes.append(change_buf, 0)
        k += 1
    }
    when gosyswin.read_directory_changes(dir_handle, change_buf, false, 1, overlapped_mem, 0) is {
        Result.ok(value: changed) => { testing.is_true(changed >= 0) }
        Result.error(problem: e) => {
            testing.is_true(e.code > 0, "ReadDirectoryChangesW error code")
        }
    }
    // CancelIoEx / CancelIo on the same handle (no-op or cancellation must not crash).
    when gosyswin.cancel_io_ex(dir_handle, overlapped_mem) is {
        Result.ok(value: _) => { }
        Result.error(problem: e) => { testing.is_true(e.code > 0, "CancelIoEx error code") }
    }
    when gosyswin.cancel_io(dir_handle) is {
        Result.ok(value: _) => { }
        Result.error(problem: e) => { testing.is_true(e.code > 0, "CancelIo error code") }
    }
    expect_unit(gosyswin.close_handle(dir_handle), "CloseHandle dir")
    _runtime_mem_free(overlapped_mem)

    // Process APIs (current process).
    let pid = os.process_id()
    let process_handle = expect_ok_int(gosyswin.open_process(0x00100400, false, pid), "OpenProcess")
    testing.is_true(process_handle != 0)
    let exit_code = expect_ok_int(gosyswin.get_exit_code_process(process_handle), "GetExitCodeProcess")
    testing.is_true(exit_code >= 0)
    when gosyswin.get_process_times(process_handle) is {
        Result.ok(value: times) => {
            testing.is_true(times.creationtime.lowdatetime != 0 or times.kerneltime.lowdatetime != 0 or times.usertime.lowdatetime != 0, "GetProcessTimes")
        }
        Result.error(problem: e) => { testing.fail("GetProcessTimes: " + e.message) }
    }
    testing.equal(expect_ok_int(gosyswin.wait_for_single_object(process_handle, 0), "WaitForSingleObject"), 258, "WaitForSingleObject timeout")
    expect_unit(gosyswin.close_handle(process_handle), "CloseHandle process")

    // Toolhelp snapshot.
    let snapshot = expect_ok_int(gosyswin.create_toolhelp32_snapshot(2, 0), "CreateToolhelp32Snapshot")
    when gosyswin.process32_first(snapshot) is {
        Result.ok(value: entry) => {
            testing.equal(entry.size, 568, "PROCESSENTRY32 size")
            testing.is_true(entry.processid >= 0, "process32 first pid")
            testing.is_true(entry.exefile.length() > 0, "process32 exe name")
            let mutable count = 1
            let mutable keep_going = true
            while keep_going and count < 5000 {
                when gosyswin.process32_next(snapshot) is {
                    Result.ok(value: next) => {
                        testing.is_true(next.size == 568, "process32 next size")
                        count += 1
                    }
                    Result.error(problem: _) => { keep_going = false }
                }
            }
            testing.is_true(count >= 2, "process32 enumerated multiple processes")
        }
        Result.error(problem: e) => { testing.fail("Process32First: " + e.message) }
    }
    expect_unit(gosyswin.close_handle(snapshot), "CloseHandle snapshot")

    // CreateProcessAsUser error path (token without required privileges / empty app).
    when gosyswin.create_process_as_user(0, "", "", false, 0, [], "", Option.none) is {
        Result.ok(value: _) => { testing.fail("CreateProcessAsUser invalid token should fail") }
        Result.error(problem: e) => { testing.is_true(e.code > 0) }
    }
    when gosyswin.exec("cmd.exe", [], []) is {
        Result.ok(value: _) => { testing.fail("Exec should fail on Windows") }
        Result.error(problem: e) => { testing.equal(e.code, SYSCALL_EWINDOWS, "Exec EWINDOWS") }
    }
    expect_unit(gosyswin.set_nonblock(0, true), "SetNonblock no-op")

    // I/O completion port round trip.
    let iocp = expect_ok_int(gosyswin.create_io_completion_port(-1, 0, 0, 0), "CreateIoCompletionPort")
    testing.is_true(iocp != 0)
    expect_unit(gosyswin.post_queued_completion_status(iocp, 42, 7, 0), "PostQueuedCompletionStatus")
    when gosyswin.get_queued_completion_status(iocp, 0) is {
        Result.ok(value: status) => {
            testing.equal(status.bytes_transferred, 42)
            testing.equal(status.completion_key, 7)
            testing.equal(status.overlapped, 0)
        }
        Result.error(problem: e) => { testing.fail("GetQueuedCompletionStatus: " + e.message) }
    }
    expect_unit(gosyswin.close_handle(iocp), "CloseHandle IOCP")

    expect_unit(filesystem.remove_all(dir), "cleanup temp dir")
}

function test_security_registry_certs_net() {
    // SID conversions and SID methods.
    when gosyswin2.convert_string_sid_to_sid("S-1-5-18") is {
        Result.ok(value: sid) => {
            let typed: SID = sid
            testing.equal(typed.len(), 12, "SID len")
            testing.equal(expect_ok_string(typed.string(), "SID.String"), "S-1-5-18", "SID string")
            when typed.copy() is {
                Result.ok(value: copied_sid) => {
                    let copied: SID = copied_sid
                    testing.equal(copied.len(), 12)
                    testing.equal(expect_ok_string(copied.string(), "copied SID string"), "S-1-5-18")
                }
                Result.error(problem: e) => { testing.fail("SID.Copy: " + e.message) }
            }
            testing.equal(gosyswin2.get_length_sid(typed), 12, "GetLengthSid")
            let dest = bytes.new()
            expect_unit(gosyswin2.copy_sid(12, dest, typed), "CopySid")
            testing.equal(bytes.length(dest), 12, "CopySid dest length")
            let from_dest = SID(raw: dest)
            testing.equal(expect_ok_string(gosyswin2.convert_sid_to_string_sid(from_dest), "convert dest SID"), "S-1-5-18")
            when typed.lookup_account("") is {
                Result.ok(value: account) => {
                    testing.equal(account.account, "SYSTEM", "SID.LookupAccount account")
                    testing.equal(account.domain, "NT AUTHORITY", "SID.LookupAccount domain")
                    testing.equal(account.account_type, 5, "SID.LookupAccount type")
                }
                Result.error(problem: e) => { testing.fail("SID.LookupAccount: " + e.message) }
            }
            when gosyswin2.lookup_account_sid("", typed) is {
                Result.ok(value: account) => { testing.equal(account.account, "SYSTEM") }
                Result.error(problem: e) => { testing.fail("LookupAccountSid: " + e.message) }
            }
        }
        Result.error(problem: e) => { testing.fail("ConvertStringSidToSid: " + e.message) }
    }
    when gosyswin2.string_to_sid("S-1-5-18") is {
        Result.ok(value: sid) => {
            let typed: SID = sid
            testing.equal(typed.len(), 12)
        }
        Result.error(problem: e) => { testing.fail("StringToSid: " + e.message) }
    }
    when gosyswin2.string_to_sid("not-a-sid") is {
        Result.ok(value: _) => { testing.fail("StringToSid invalid should fail") }
        Result.error(problem: e) => { testing.is_true(e.code > 0) }
    }

    // Account name lookup.
    when gosyswin2.lookup_sid("", "SYSTEM") is {
        Result.ok(value: found) => {
            let typed: SID = found.sid
            testing.equal(expect_ok_string(typed.string(), "LookupSID SID string"), "S-1-5-18")
            testing.equal(found.domain, "NT AUTHORITY")
        }
        Result.error(problem: e) => { testing.fail("LookupSID: " + e.message) }
    }
    when gosyswin2.lookup_account_name("", "") is {
        Result.ok(value: _) => { testing.fail("LookupAccountName empty should fail") }
        Result.error(problem: e) => { testing.equal(e.code, SYSCALL_EINVAL) }
    }
    when gosyswin2.lookup_sid("", "NoSuchAccountZZZ") is {
        Result.ok(value: _) => { testing.fail("LookupSID missing should fail") }
        Result.error(problem: e) => { testing.is_true(e.code > 0) }
    }
    when gosyswin2.lookup_account_name("", "SYSTEM") is {
        Result.ok(value: entry) => {
            let typed: SID = entry.sid
            testing.equal(expect_ok_string(typed.string(), "LookupAccountName SID"), "S-1-5-18")
        }
        Result.error(problem: e) => { testing.fail("LookupAccountName SYSTEM: " + e.message) }
    }

    // Name translation APIs: GetUserNameEx works on a workgroup machine;
    // TranslateName/TranslateAccountName are called and either succeed or
    // return the real Windows domain-lookup error (1355 on this host).
    when gosyswin2.get_user_name_ex(2) is {
        Result.ok(value: username) => {
            testing.is_true(username.length() > 0, "GetUserNameEx non-empty")
            when gosyswin2.translate_name(username, 2, 2) is {
                Result.ok(value: translated) => { testing.is_true(translated.length() > 0) }
                Result.error(problem: e) => { testing.is_true(e.code > 0) }
            }
            when gosyswin2.translate_account_name(username, 2, 2, 256) is {
                Result.ok(value: translated) => { testing.is_true(translated.length() > 0) }
                Result.error(problem: e) => { testing.is_true(e.code > 0) }
            }
        }
        Result.error(problem: e) => { testing.fail("GetUserNameEx: " + e.message) }
    }
    when gosyswin2.translate_name("NoSuchAccountZZZ", 2, 2) is {
        Result.ok(value: _) => { testing.fail("TranslateName missing should fail") }
        Result.error(problem: e) => { testing.is_true(e.code > 0) }
    }

    // Tokens, token user/primary group, profile directory.
    when gosyswin2.open_current_process_token() is {
        Result.ok(value: token) => {
            testing.is_true(token != 0, "OpenCurrentProcessToken")
            when gosyswin2.get_token_information(token, 1) is {
                Result.ok(value: data) => { testing.is_true(bytes.length(data) >= 16, "GetTokenInformation TokenUser size") }
                Result.error(problem: e) => { testing.fail("GetTokenInformation: " + e.message) }
            }
            when gosyswin2.token_get_token_user(token) is {
                Result.ok(value: user) => {
                    let sid = user.user.sid
                    let typed: SID = sid
                    testing.is_true(typed.len() >= 12, "token user SID len")
                    let sid_text = expect_ok_string(typed.string(), "token user SID string")
                    testing.is_true(strings.starts_with(sid_text, "S-1-"), "token user SID format")
                }
                Result.error(problem: e) => { testing.fail("GetTokenUser: " + e.message) }
            }
            when gosyswin2.token_get_token_primary_group(token) is {
                Result.ok(value: group) => {
                    let sid = group.primary_group
                    let typed: SID = sid
                    let sid_text = expect_ok_string(typed.string(), "primary group SID string")
                    testing.is_true(strings.starts_with(sid_text, "S-1-"), "primary group SID format")
                }
                Result.error(problem: e) => { testing.fail("GetTokenPrimaryGroup: " + e.message) }
            }
            let profile = expect_ok_string(gosyswin2.get_user_profile_directory(token), "GetUserProfileDirectory")
            testing.is_true(profile.length() > 0, "profile directory non-empty")
            let profile2 = expect_ok_string(gosyswin2.token_get_user_profile_directory(token), "Token.GetUserProfileDirectory")
            testing.equal(profile2, profile, "profile directory alias")
            expect_unit(gosyswin2.token_close(token), "Token.Close")
        }
        Result.error(problem: e) => { testing.fail("OpenCurrentProcessToken: " + e.message) }
    }
    when gosyswin2.open_process_token(-1, 8) is {
        Result.ok(value: token) => {
            testing.is_true(token != 0)
            expect_unit(gosyswin2.token_close(token), "OpenProcessToken close")
        }
        Result.error(problem: e) => { testing.fail("OpenProcessToken: " + e.message) }
    }

    // Registry: HKLM\SOFTWARE\Microsoft\Windows NT\CurrentVersion.
    when gosyswin2.reg_open_key_ex(2147483650, "SOFTWARE\\Microsoft\\Windows NT\\CurrentVersion", 0, 131097) is {
        Result.ok(value: key) => {
            when gosyswin2.reg_query_info_key(key) is {
                Result.ok(value: info) => {
                    testing.is_true(info.subkeys > 0, "RegQueryInfoKey subkeys")
                    testing.is_true(info.values > 0, "RegQueryInfoKey values")
                }
                Result.error(problem: e) => { testing.fail("RegQueryInfoKey: " + e.message) }
            }
            when gosyswin2.reg_enum_key_ex(key, 0) is {
                Result.ok(value: first) => { testing.is_true(first.name.length() > 0, "RegEnumKeyEx name") }
                Result.error(problem: e) => { testing.fail("RegEnumKeyEx: " + e.message) }
            }
            when gosyswin2.reg_query_value_ex(key, "ProductName") is {
                Result.ok(value: value) => {
                    testing.equal(value.value_type, 1, "ProductName REG_SZ")
                    testing.is_true(bytes.length(value.data) > 0, "ProductName data")
                    when utf8.utf16_le_decode(value.data) is {
                        Result.ok(value: text) => { testing.is_true(strings.starts_with(text, "Windows"), "ProductName starts with Windows") }
                        Result.error(problem: e) => { testing.fail("decode ProductName: " + e.message) }
                    }
                }
                Result.error(problem: e) => { testing.fail("RegQueryValueEx: " + e.message) }
            }
            when gosyswin2.reg_query_value_ex(key, "NoSuchValueZZZ") is {
                Result.ok(value: _) => { testing.fail("RegQueryValueEx missing should fail") }
                Result.error(problem: e) => { testing.equal(e.code, 2, "missing registry value code") }
            }
            expect_unit(gosyswin2.reg_close_key(key), "RegCloseKey")
        }
        Result.error(problem: e) => { testing.fail("RegOpenKeyEx: " + e.message) }
    }
    when gosyswin2.reg_open_key_ex(2147483650, "SOFTWARE\\NoSuchKeyZZZ", 0, 131097) is {
        Result.ok(value: _) => { testing.fail("RegOpenKeyEx missing should fail") }
        Result.error(problem: e) => { testing.is_true(e.code > 0) }
    }

    // CryptoAPI provider acquire/release.
    when gosyswin2.crypt_acquire_context("", "", 1, 4026531840) is {
        Result.ok(value: provider) => {
            testing.is_true(provider != 0, "CryptAcquireContext handle")
            expect_unit(gosyswin2.crypt_release_context(provider, 0), "CryptReleaseContext")
        }
        Result.error(problem: e) => { testing.fail("CryptAcquireContext: " + e.message) }
    }

    // Certificate stores: open ROOT, enumerate a context, copy into a memory
    // store, free contexts and close stores.
    when gosyswin2.cert_open_system_store(0, "ROOT") is {
        Result.ok(value: store) => {
            testing.is_true(store != 0)
            when gosyswin2.cert_enum_certificates_in_store(store, 0) is {
                Result.ok(value: ctx) => {
                    testing.is_true(ctx != 0, "cert context")
                    when gosyswin2.cert_open_store(2, 0, 0, 0, 0) is {
                        Result.ok(value: memory_store) => {
                            testing.is_true(memory_store != 0)
                            when gosyswin2.cert_add_certificate_context_to_store(memory_store, ctx, 4) is {
                                Result.ok(value: added) => {
                                    testing.is_true(added != 0, "added cert context")
                                    expect_unit(gosyswin2.cert_free_certificate_context(added), "free added cert")
                                }
                                Result.error(problem: e) => { testing.fail("CertAddCertificateContextToStore: " + e.message) }
                            }
                            expect_unit(gosyswin2.cert_close_store(memory_store, 0), "CertCloseStore memory")
                        }
                        Result.error(problem: e) => { testing.fail("CertOpenStore memory: " + e.message) }
                    }
                    expect_unit(gosyswin2.cert_free_certificate_context(ctx), "CertFreeCertificateContext")
                }
                Result.error(problem: e) => { testing.fail("CertEnumCertificatesInStore: " + e.message) }
            }
            expect_unit(gosyswin2.cert_close_store(store, 0), "CertCloseStore ROOT")
        }
        Result.error(problem: e) => { testing.fail("CertOpenSystemStore: " + e.message) }
    }

    // NetAPI join information and user info.
    when gosyswin2.net_get_join_information("") is {
        Result.ok(value: join) => {
            testing.is_true(join.name.length() > 0, "NetGetJoinInformation name")
            testing.is_true(join.buffer_type >= 1 and join.buffer_type <= 3, "NetGetJoinInformation type")
        }
        Result.error(problem: e) => { testing.fail("NetGetJoinInformation: " + e.message) }
    }
    let username = os.environment_or("USERNAME", "Administrator")
    when gosyswin2.net_user_get_info("", username, 0) is {
        Result.ok(value: ptr) => {
            testing.is_true(ptr != 0, "NetUserGetInfo level 0 pointer")
            let info_name = gosyswin2.net_user_info0_name(ptr)
            testing.is_true(info_name.length() > 0, "NetUserGetInfo level 0 name")
            expect_unit(gosyswin2.net_api_buffer_free(ptr), "NetApiBufferFree level 0")
        }
        Result.error(problem: e) => { testing.fail("NetUserGetInfo level 0: " + e.message) }
    }
    when gosyswin2.net_user_get_info("", username, 10) is {
        Result.ok(value: ptr) => {
            testing.is_true(ptr != 0, "NetUserGetInfo level 10 pointer")
            let info = gosyswin2.net_user_info10(ptr)
            testing.is_true(info.name.length() > 0, "NetUserGetInfo level 10 name")
            expect_unit(gosyswin2.net_api_buffer_free(ptr), "NetApiBufferFree level 10")
        }
        Result.error(problem: e) => { testing.fail("NetUserGetInfo level 10: " + e.message) }
    }
    when gosyswin2.net_user_get_info("", "NoSuchUserZZZ", 0) is {
        Result.ok(value: _) => { testing.fail("NetUserGetInfo missing should fail") }
        Result.error(problem: e) => { testing.is_true(e.code > 0) }
    }

    // DNS name comparison.
    testing.is_true(gosyswin2.dns_name_compare("example.com", "EXAMPLE.COM"), "DnsNameCompare equal")
    testing.is_false(gosyswin2.dns_name_compare("example.com", "example.org"), "DnsNameCompare different")
}

function test_winsock() {
    let wsa = gowinnet.wsa_startup(514)
    when wsa is {
        Result.ok(value: info) => {
            testing.equal(info.version, 514, "WSAStartup version")
            testing.is_true(info.description.length() > 0, "WSAStartup description")
        }
        Result.error(problem: e) => { testing.fail("WSAStartup: " + e.message) }
    }
    testing.equal(gowinnet.wsa_refs(), 1, "WSA ref count")

    // SocketDisableIPv6 flag controls AF_INET6.
    testing.is_false(gowinnet.socket_disable_ipv6(), "SocketDisableIPv6 default")
    gowinnet.set_socket_disable_ipv6(true)
    testing.is_true(gowinnet.socket_disable_ipv6())
    when gowinnet.socket(23, 1, 6) is {
        Result.ok(value: _) => { testing.fail("Socket(AF_INET6) should fail when disabled") }
        Result.error(problem: e) => { testing.equal(e.code, SYSCALL_EAFNOSUPPORT, "disabled IPv6 code") }
    }
    gowinnet.set_socket_disable_ipv6(false)

    // TCP listener/client pair: Socket, bind, getsockname, listen, connect, accept, getpeername.
    let server = expect_ok_int(gowinnet.socket(2, 1, 6), "Socket server")
    let loopback = bytes.new(4)
    bytes.append(loopback, 127)
    bytes.append(loopback, 0)
    bytes.append(loopback, 0)
    bytes.append(loopback, 1)
    expect_unit(gowinnet.bind(server, Sockaddr.inet4(value: SockaddrInet4(port: 0, addr: loopback))), "bind loopback")
    let mutable bound_port = 0
    when gowinnet.getsockname(server) is {
        Result.ok(value: sa) => {
            when sa is {
                Sockaddr.inet4(value: v) => {
                    bound_port = v.port
                    testing.is_true(v.port > 0, "getsockname bound port")
                    testing.equal(bytes.length(v.addr), 4, "getsockname addr len")
                    testing.equal(_runtime_bytes_get(v.addr, 0), 127, "getsockname addr0")
                    testing.equal(_runtime_bytes_get(v.addr, 3), 1, "getsockname addr3")
                }
                Sockaddr.inet6(value: _) => { testing.fail("getsockname expected inet4") }
                Sockaddr.unix(value: _) => { testing.fail("getsockname expected inet4") }
            }
        }
        Result.error(problem: e) => { testing.fail("Getsockname: " + e.message) }
    }
    expect_unit(gowinnet.listen(server, 4), "listen")
    let client = expect_ok_int(gowinnet.socket(2, 1, 6), "Socket client")
    expect_unit(gowinnet.connect(client, Sockaddr.inet4(value: SockaddrInet4(port: bound_port, addr: loopback))), "connect")
    let accepted = expect_ok_int(gowinnet.accept(server), "accept")
    when gowinnet.getpeername(accepted) is {
        Result.ok(value: sa) => {
            when sa is {
                Sockaddr.inet4(value: v) => {
                    testing.is_true(v.port > 0, "getpeername peer port")
                    testing.equal(bytes.length(v.addr), 4)
                }
                Sockaddr.inet6(value: _) => { testing.fail("getpeername expected inet4") }
                Sockaddr.unix(value: _) => { testing.fail("getpeername expected inet4") }
            }
        }
        Result.error(problem: e) => { testing.fail("Getpeername: " + e.message) }
    }

    // Socket options.
    testing.equal(expect_ok_int(gowinnet.getsockopt_int(client, 65535, 4104), "GetsockoptInt SO_TYPE"), 1, "SO_TYPE stream")
    expect_unit(gowinnet.setsockopt_int(client, 65535, 4, 1), "SetsockoptInt SO_REUSEADDR")
    testing.equal(expect_ok_int(gowinnet.getsockopt_int(client, 65535, 4), "GetsockoptInt SO_REUSEADDR"), 1)
    expect_unit(gowinnet.setsockopt_linger(client, 65535, 128, Linger(onoff: 1, linger: 5)), "SetsockoptLinger on")
    expect_unit(gowinnet.setsockopt_linger(client, 65535, 128, Linger(onoff: 0, linger: 0)), "SetsockoptLinger off")
    when gowinnet.setsockopt_timeval(client, 65535, 4102, Timeval(sec: 1, usec: 0)) is {
        Result.ok(value: _) => { testing.fail("SetsockoptTimeval should fail on Windows") }
        Result.error(problem: e) => { testing.equal(e.code, SYSCALL_EWINDOWS) }
    }
    let ttl_bytes = bytes.new(4)
    bytes.append(ttl_bytes, 64)
    bytes.append(ttl_bytes, 0)
    bytes.append(ttl_bytes, 0)
    bytes.append(ttl_bytes, 0)
    expect_unit(gowinnet.setsockopt_inet4_addr(client, 0, 4, ttl_bytes), "SetsockoptInet4Addr IP_TTL")
    testing.equal(expect_ok_int(gowinnet.getsockopt_int(client, 0, 4), "GetsockoptInt IP_TTL"), 64)
    when gowinnet.getsockopt(client, 65535, 4104, 16) is {
        Result.ok(value: data) => {
            testing.equal(bytes.length(data), 4, "Getsockopt SO_TYPE bytes")
            testing.equal(_runtime_bytes_get(data, 0), 1)
        }
        Result.error(problem: e) => { testing.fail("Getsockopt: " + e.message) }
    }
    let sockdata = bytes.new(4)
    bytes.append(sockdata, 1)
    bytes.append(sockdata, 0)
    bytes.append(sockdata, 0)
    bytes.append(sockdata, 0)
    expect_unit(gowinnet.setsockopt(client, 65535, 4, sockdata), "Setsockopt SO_REUSEADDR bytes")

    // IPMreq / IPv6Mreq joins on UDP sockets.
    let udp = expect_ok_int(gowinnet.socket(2, 2, 17), "Socket UDP")
    let group = bytes.new(4)
    bytes.append(group, 239)
    bytes.append(group, 255)
    bytes.append(group, 0)
    bytes.append(group, 1)
    let iface = bytes.new(4)
    bytes.append(iface, 127)
    bytes.append(iface, 0)
    bytes.append(iface, 0)
    bytes.append(iface, 1)
    expect_unit(gowinnet.setsockopt_ip_mreq(udp, 0, 12, IPMreq(multiaddr: group, interface_field: iface)), "SetsockoptIPMreq join")
    expect_unit(gowinnet.closesocket(udp), "closesocket UDP")
    let udp6 = expect_ok_int(gowinnet.socket(23, 2, 17), "Socket UDP6")
    let g6 = bytes.new(16)
    bytes.append(g6, 255)
    bytes.append(g6, 2)
    let mutable gi = 2
    while gi < 16 {
        bytes.append(g6, 0)
        gi += 1
    }
    expect_unit(gowinnet.setsockopt_ipv6_mreq(udp6, 41, 12, IPv6Mreq(multiaddr: g6, interface_field: 1)), "SetsockoptIPv6Mreq join")
    expect_unit(gowinnet.closesocket(udp6), "closesocket UDP6")

    // WSAIoctl SIO_GET_EXTENSION_FUNCTION_POINTER for ConnectEx.
    let guid = gowinnet.wsai_connectex()
    testing.equal(guid.data1, 631375801, "WSAID_CONNECTEX data1")
    let guid_bytes = bytes.new(16)
    append_u32_le(guid_bytes, guid.data1)
    bytes.append(guid_bytes, guid.data2 & 255)
    bytes.append(guid_bytes, (guid.data2 >> 8) & 255)
    bytes.append(guid_bytes, guid.data3 & 255)
    bytes.append(guid_bytes, (guid.data3 >> 8) & 255)
    bytes.append_bytes(guid_bytes, guid.data4)
    when gowinnet.wsa_ioctl(client, 3355443206, guid_bytes, 8, 0, 0) is {
        Result.ok(value: out) => {
            testing.equal(bytes.length(out), 8, "WSAIoctl ConnectEx pointer size")
            let mutable nonzero = false
            let mutable k = 0
            while k < 8 {
                if _runtime_bytes_get(out, k) != 0 then { nonzero = true }
                k += 1
            }
            testing.is_true(nonzero, "WSAIoctl ConnectEx pointer non-zero")
        }
        Result.error(problem: e) => { testing.fail("WSAIoctl: " + e.message) }
    }
    when gowinnet.connect_ex(12345, Sockaddr.inet4(value: SockaddrInet4(port: bound_port, addr: loopback)), 0, 0, 0, 0) is {
        Result.ok(value: _) => { testing.fail("ConnectEx invalid socket should fail") }
        Result.error(problem: e) => { testing.is_true(e.code > 0, "ConnectEx error code") }
    }
    when gowinnet.accept_ex(12345, 12346, 0, 0, 16, 16, 0, 0) is {
        Result.ok(value: _) => { testing.fail("AcceptEx invalid socket should fail") }
        Result.error(problem: e) => { testing.is_true(e.code > 0, "AcceptEx error code") }
    }
    when gowinnet.transmit_file(12345, 0, 0, 0, 0, 0, 0) is {
        Result.ok(value: _) => { testing.fail("TransmitFile invalid socket should fail") }
        Result.error(problem: e) => { testing.is_true(e.code > 0, "TransmitFile error code") }
    }
    let accept_buf = _runtime_mem_alloc(256)
    let lrsa = _runtime_mem_alloc(8)
    let lrsalen = _runtime_mem_alloc(4)
    let rrsa = _runtime_mem_alloc(8)
    let rrsalen = _runtime_mem_alloc(4)
    expect_unit(gowinnet.get_accept_ex_sockaddrs(accept_buf, 0, 16, 16, lrsa, lrsalen, rrsa, rrsalen), "GetAcceptExSockaddrs")
    _runtime_mem_free(accept_buf)
    _runtime_mem_free(lrsa)
    _runtime_mem_free(lrsalen)
    _runtime_mem_free(rrsa)
    _runtime_mem_free(rrsalen)

    // WSAEnumProtocolsW.
    when gowinnet.wsa_enum_protocols([6]) is {
        Result.ok(value: protocols) => {
            testing.is_true(protocols.length() >= 1, "WSAEnumProtocols count")
            let mutable found_tcp = false
            let mutable i = 0
            while i < protocols.length() {
                if protocols[i].protocol == 6 and protocols[i].protocolname.length() > 0 then {
                    found_tcp = true
                }
                i += 1
            }
            testing.is_true(found_tcp, "WSAEnumProtocols TCP entry")
        }
        Result.error(problem: e) => { testing.fail("WSAEnumProtocols: " + e.message) }
    }

    // Protocol and service databases.
    when gowinnet.get_proto_by_name("tcp") is {
        Result.ok(value: proto) => {
            testing.equal(proto.proto, 6, "GetProtoByName tcp")
            testing.equal(proto.name, "tcp")
        }
        Result.error(problem: e) => { testing.fail("GetProtoByName: " + e.message) }
    }
    when gowinnet.get_serv_by_name("http", "tcp") is {
        Result.ok(value: service) => {
            testing.equal(service.port, 80, "GetServByName http port")
            testing.equal(service.proto, "tcp")
        }
        Result.error(problem: e) => { testing.fail("GetServByName: " + e.message) }
    }

    // Adapter and interface queries.
    when gowinnet.get_adapters_info() is {
        Result.ok(value: adapters) => {
            testing.is_true(adapters.length() >= 1, "GetAdaptersInfo entries")
            let first = adapters[0]
            testing.is_true(first.adaptername.length() > 0, "adapter name")
            testing.is_true(first.index > 0, "adapter index")
            when gowinnet.get_if_entry(first.index) is {
                Result.ok(value: row) => {
                    testing.is_true(row.name.length() > 0, "GetIfEntry name")
                    testing.is_true(row.mtu > 0, "GetIfEntry mtu")
                    testing.equal(row.index, first.index, "GetIfEntry index")
                }
                Result.error(problem: e) => { testing.fail("GetIfEntry: " + e.message) }
            }
        }
        Result.error(problem: e) => { testing.fail("GetAdaptersInfo: " + e.message) }
    }

    // RawSockaddrAny.Sockaddr parsing (IPv4 and abstract Unix domain path).
    let raw4 = RawSockaddrAny(
        addr: RawSockaddr(family: 2, data: raw_sockaddr_data_inet4(8080, 127, 0, 0, 1)),
        pad: bytes.new())
    when gowinnet.raw_sockaddr_any_sockaddr(raw4) is {
        Result.ok(value: sa) => {
            when sa is {
                Sockaddr.inet4(value: v) => {
                    testing.equal(v.port, 8080)
                    testing.equal(bytes.length(v.addr), 4)
                    testing.equal(_runtime_bytes_get(v.addr, 0), 127)
                }
                Sockaddr.inet6(value: _) => { testing.fail("expected inet4") }
                Sockaddr.unix(value: _) => { testing.fail("expected inet4") }
            }
        }
        Result.error(problem: e) => { testing.fail("RawSockaddrAny inet4: " + e.message) }
    }
    let unix_data = bytes.new(8)
    bytes.append(unix_data, 0)
    bytes.append(unix_data, 97)
    bytes.append(unix_data, 98)
    bytes.append(unix_data, 99)
    let raw_unix = RawSockaddrAny(addr: RawSockaddr(family: 1, data: unix_data), pad: bytes.new())
    when gowinnet.raw_sockaddr_any_sockaddr(raw_unix) is {
        Result.ok(value: sa) => {
            when sa is {
                Sockaddr.unix(value: u) => { testing.equal(u.name, "@abc", "abstract unix name") }
                Sockaddr.inet4(value: _) => { testing.fail("expected unix") }
                Sockaddr.inet6(value: _) => { testing.fail("expected unix") }
            }
        }
        Result.error(problem: e) => { testing.fail("RawSockaddrAny unix: " + e.message) }
    }

    // RawConn / Conn wrapper methods.
    let raw_conn = gowinnet.new_raw_conn(123, "tcp")
    let typed_raw: RawConn = raw_conn
    expect_unit(typed_raw.control(function(handle: integer) {
        testing.equal(handle, 123, "RawConn.Control handle")
    }), "RawConn.Control")
    expect_unit(typed_raw.read(function(handle: integer) -> boolean {
        return handle == 123
    }), "RawConn.Read")
    expect_unit(typed_raw.write(function(handle: integer) -> boolean {
        return handle == 123
    }), "RawConn.Write")
    let closed_raw = RawConn(handle: 0, network: "")
    when closed_raw.control(function(handle: integer) { }) is {
        Result.ok(value: _) => { testing.fail("closed RawConn control should fail") }
        Result.error(problem: e) => { testing.equal(e.code, 6) }
    }
    let conn = gowinnet.new_conn(456, "tcp")
    let typed_conn: Conn = conn
    when typed_conn.syscall_conn() is {
        Result.ok(value: raw) => {
            testing.equal(raw.handle, 456, "Conn.SyscallConn handle")
            testing.equal(raw.network, "tcp", "Conn.SyscallConn network")
        }
        Result.error(problem: e) => { testing.fail("Conn.SyscallConn: " + e.message) }
    }

    // Close connected sockets, then GetAddrInfoW + FreeAddrInfoW.
    expect_unit(gowinnet.closesocket(accepted), "closesocket accepted")
    expect_unit(gowinnet.closesocket(client), "closesocket client")
    expect_unit(gowinnet.closesocket(server), "closesocket server")

    let gai_addr = gowinffi.get_addr_info_address()
    testing.is_true(gai_addr != 0, "GetAddrInfoW address loaded")
    let host = gowinffi.alloc_wstr("localhost")
    let info_out = _runtime_mem_alloc(8)
    gowinffi.write_u64(info_out, 0, 0)
    let gai = gowinffi.call_raw(gai_addr, [host, 0, 0, info_out])
    let info_ptr = gowinffi.read_pointer(info_out, 0)
    testing.equal(gai.r1, 0, "GetAddrInfoW localhost status")
    testing.is_true(info_ptr != 0, "GetAddrInfoW result pointer")
    if info_ptr != 0 then { gosyswin2.free_addr_info_w(info_ptr) }
    _runtime_mem_free(host)
    _runtime_mem_free(info_out)

    // Optional real DNS record list free when DnsQuery_W succeeds.
    when gowinffi.api("dnsapi.dll", "DnsQuery_W") is {
        Result.ok(value: query_addr) => {
            let qname = gowinffi.alloc_wstr("localhost")
            let records_out = _runtime_mem_alloc(8)
            gowinffi.write_u64(records_out, 0, 0)
            let q = gowinffi.call_raw(query_addr, [qname, 1, 0, 0, records_out, 0])
            let records_ptr = gowinffi.read_pointer(records_out, 0)
            if q.r1 == 0 and records_ptr != 0 then {
                gosyswin2.dns_record_list_free(records_ptr, 0)
            }
            _runtime_mem_free(qname)
            _runtime_mem_free(records_out)
        }
        Result.error(problem: _) => { }
    }

    expect_unit(gowinnet.wsacleanup(), "WSACleanup")
    testing.equal(gowinnet.wsa_refs(), 0, "WSA ref count after cleanup")
}

function main() {
    test_ffi()
    test_command_env_startup()
    test_files_processes_iocp()
    test_security_registry_certs_net()
    test_winsock()
}
