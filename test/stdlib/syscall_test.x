import bufio
import bytes
import errors
import os
import syscall
import testing

function main() {
    testing.equal(syscall.MAX_PATH, 260)
    testing.equal(syscall.O_RDONLY, 0)
    testing.equal(syscall.ERROR_FILE_NOT_FOUND, 2)
    testing.equal(syscall.SIGINT, 2)
    testing.equal(syscall.escape_arg("plain"), "plain")
    testing.equal(syscall.escape_arg("a b"), "\"a b\"")
    testing.equal(syscall.ntohs(0x1234), 0x3412)
    let ft = syscall.nsec_to_filetime(0)
    testing.equal(ft.lowdatetime, 3577643008)
    testing.equal(ft.highdatetime, 27111902)
    testing.equal(syscall.filetime_nanoseconds(ft), 0)
    let ts = syscall.nsec_to_timespec(2500000000)
    testing.equal(ts.sec, 2)
    testing.equal(ts.nsec, 500000000)
    testing.equal(syscall.timespec_nano(ts), 2500000000)
    let tv = syscall.nsec_to_timeval(1500)
    testing.equal(tv.sec, 0)
    testing.equal(tv.usec, 2)
    let ws = WaitStatus(exitcode: 7)
    testing.is_true(syscall.wait_status_exited(ws))
    testing.equal(syscall.wait_status_exit_status(ws), 7)
    testing.equal(syscall.wait_status_signal(ws), -1)
    testing.is_true(syscall.errno_timeout(SYSCALL_EAGAIN))
    testing.is_true(syscall.errno_temporary(SYSCALL_EINTR))
    testing.is_false(syscall.errno_temporary(SYSCALL_ERROR_ACCESS_DENIED))
    let target = errors.new(kind: ErrorKind.not_found, message: "missing")
    testing.is_true(syscall.errno_is(SYSCALL_ERROR_FILE_NOT_FOUND, target))
    testing.is_false(syscall.errno_is(SYSCALL_ERROR_ACCESS_DENIED, target))
    testing.equal(syscall.signal_string(2), "interrupt")
    testing.equal(syscall.signal_string(99), "signal 99")
    let random = syscall.byte_slice_from_string("abc")
    testing.is_true(errors.is_ok(random))
    testing.is_true(errors.is_error(syscall.byte_slice_from_string("a\x00b")))
    when random is {
        Result.ok(value: data) => { testing.equal(bytes.length(data), 4) }
        Result.error(problem: _) => { }
    }
    testing.equal(syscall.timespec_to_nsec(ts), 2500000000)
    let units = syscall.string_to_utf16("Aé")
    testing.equal(units.length(), 3)
    testing.equal(units[0], 65)
    testing.equal(units[1], 233)
    testing.equal(units[2], 0)
    testing.equal(syscall.utf16_to_string(units), "Aé")
    testing.equal(syscall.utf16_to_string([72, 0, 105]), "H")
    testing.is_true(errors.is_ok(syscall.utf16_from_string("ok")))
    testing.is_true(errors.is_error(syscall.utf16_from_string("a\x00b")))
    let mutable lib_name = "libc.so.6"
    let mutable sym_name = "getpid"
    if os.is_windows() then {
        lib_name = "kernel32.dll"
        sym_name = "GetCurrentProcessId"
    }
    let opened = syscall.load_library(lib_name)
    when opened is {
        Result.ok(value: lib_handle) => {
            testing.is_true(lib_handle > 0)
            let found = syscall.get_proc_address(lib_handle, sym_name)
            when found is {
                Result.ok(value: addr) => { testing.is_true(addr > 0) }
                Result.error(problem: e) => { testing.fail(e.message) }
            }
            testing.is_true(errors.is_ok(syscall.free_library(lib_handle)))
        }
        Result.error(problem: e) => { testing.fail(e.message) }
    }
    testing.is_true(errors.is_error(syscall.load_library("x-no-such-library-981273.dll")))
    let loaded = syscall.load_dll(lib_name)
    when loaded is {
        Result.ok(value: dll) => {
            testing.equal(dll.name, lib_name)
            testing.is_true(dll.handle > 0)
            let proc_result = syscall.dll_find_proc(dll, sym_name)
            when proc_result is {
                Result.ok(value: proc) => {
                    testing.equal(proc.name, sym_name)
                    testing.is_true(syscall.proc_addr(proc) > 0)
                    testing.is_true(errors.is_ok(syscall.proc_find(proc)))
                }
                Result.error(problem: e) => { testing.fail(e.message) }
            }
            testing.is_true(errors.is_error(syscall.dll_find_proc(dll, "x_no_such_symbol_981273")))
            let must_proc = syscall.dll_must_find_proc(dll, sym_name)
            testing.equal(must_proc.name, sym_name)
            testing.is_true(errors.is_ok(syscall.dll_release(dll)))
        }
        Result.error(problem: e) => { testing.fail(e.message) }
    }
    let must_dll = syscall.must_load_dll(lib_name)
    testing.is_true(must_dll.handle > 0)
    testing.is_true(errors.is_ok(syscall.dll_release(must_dll)))
    let mutable lazy = syscall.new_lazy_dll(lib_name)
    let early_proc = syscall.lazy_dll_new_proc(lazy, sym_name)
    testing.equal(syscall.lazy_dll_handle(lazy) > 0, true)
    let lazy_load = syscall.lazy_dll_load(lazy)
    testing.is_true(errors.is_ok(lazy_load))
    let late_proc = syscall.lazy_dll_new_proc(lazy, sym_name)
    let mutable late_proc_mut = late_proc
    testing.is_true(errors.is_ok(syscall.lazy_proc_find(late_proc_mut)))
    testing.is_true(syscall.lazy_proc_addr(late_proc_mut) > 0)
    let mutable early_proc_mut = early_proc
    testing.is_true(syscall.lazy_proc_addr(early_proc_mut) > 0)
    let missing = syscall.new_lazy_dll("x-no-such-library-981273.dll")
    let missing_proc = syscall.lazy_dll_new_proc(missing, "nope")
    let mutable missing_proc_mut = missing_proc
    testing.is_true(errors.is_error(syscall.lazy_proc_find(missing_proc_mut)))
    testing.equal(syscall.errno_error(0), "The operation completed successfully.")
    testing.equal(syscall.errno_error(2), "The system cannot find the file specified.")
    let dll_err = DLLError(err: 2, objname: "Foo", msg: "")
    testing.equal(syscall.dll_error_error(dll_err), "Foo: The system cannot find the file specified.")
    let unwrapped = syscall.dll_error_unwrap(dll_err)
    testing.equal(unwrapped.code, 2)
    testing.equal(syscall.INVALID_HANDLE, -1)
    testing.equal(syscall.TOKEN_ALL_ACCESS, 983551)
    testing.equal(syscall.TOKEN_WRITE, 131296)
    testing.equal(syscall.TOKEN_READ, 131080)
    testing.equal(syscall.TOKEN_QUERY, 8)
    testing.equal(syscall.TOKENUSER, 1)
    testing.equal(syscall.HKEY_LOCAL_MACHINE, 2147483650)
    testing.equal(syscall.HKEY_CURRENT_USER, 2147483649)
    testing.equal(bytes.length(syscall.oid_pkix_kp_server_auth()), 18)
    testing.equal(bytes.length(syscall.oid_server_gated_crypto()), 23)
    testing.equal(bytes.length(syscall.oid_sgc_netscape()), 22)
    let lock1 = syscall.fork_lock()
    let lock2 = syscall.fork_lock()
    testing.equal(lock1.handle, lock2.handle)
    testing.is_true(lock1.handle != 0)
    print("syscall ok")
}
