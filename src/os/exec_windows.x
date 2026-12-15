// Copyright 2009 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.3 — src/os/exec_windows.x
module os

import errors
import internal.syscall.windows
import runtime
import syscall
import time
import unsafe as _

function (mutable p: &Process).wait_inner() -> (&ProcessState, Error) {
    let (handle, status) = p.handle_transient_acquire()
    when status is {
        STATUS_DONE_inner => {
            return (nil, err_process_done)
        }
        STATUS_RELEASED => {
            return (nil, syscall::EINVAL)
        }
    }
    defer p.handle_transient_release()
    let (s, mutable e) = syscall::wait_for_single_object(handle as syscall::Handle, syscall::INFINITE)
    when s is {
        syscall::WAIT_OBJECT_0 => {
            break
        }
        syscall::WAIT_FAILED => {
            return (nil, new_syscall_error("WaitForSingleObject", e))
        }
        _ => {
            return (nil, errors::new("os: unexpected result from WaitForSingleObject"))
        }
    }
    let mutable ec: uint32 = 0
    e = syscall::get_exit_code_process(handle as syscall::Handle, &ec)
    if e != nil {
        return (nil, new_syscall_error("GetExitCodeProcess", e))
    }
    let mutable u = syscall::Rusage {}
    e = syscall::get_process_times(handle as syscall::Handle, &u.creation_time, &u.exit_time, &u.kernel_time, &u.user_time)
    if e != nil {
        return (nil, new_syscall_error("GetProcessTimes", e))
    }
    p.do_release(STATUS_RELEASED)
    return (&ProcessState { pid_field: p.pid, status: syscall::WaitStatus { exit_code: ec }, rusage: &u }, nil)
}

function (mutable p: &Process).signal_inner(sig: Signal) -> Error {
    let (handle, status) = p.handle_transient_acquire()
    when status is {
        STATUS_DONE_inner => {
            return err_process_done
        }
        STATUS_RELEASED => {
            return syscall::EINVAL
        }
    }
    defer p.handle_transient_release()
    if sig == kill {
        let mutable termination_handle: syscall::Handle = 0
        let mutable e = syscall::duplicate_handle(~(0 as syscall::Handle), handle as syscall::Handle, ~(0 as syscall::Handle), &termination_handle, syscall::PROCESS_TERMINATE, false, 0)
        if e != nil {
            return new_syscall_error("DuplicateHandle", e)
        }
        runtime::keep_alive(p)
        defer syscall::close_handle(termination_handle)
        e = syscall::terminate_process(termination_handle as syscall::Handle, 1)
        return new_syscall_error("TerminateProcess", e)
    }
    return syscall::EWINDOWS as syscall::Errno
}

function (ph: &ProcessHandle).close_handle() {
    syscall::close_handle(ph.handle as syscall::Handle)
}

//x:linkname find_process_inner os.findProcess
function find_process_inner(pid: integer) -> (&Process, Error) {
    const DA = syscall::STANDARD_RIGHTS_READ | syscall::PROCESS_QUERY_INFORMATION | syscall::SYNCHRONIZE
    let (h, e) = syscall::open_process(DA, false, pid as uint32)
    if e != nil {
        return (nil, new_syscall_error("OpenProcess", e))
    }
    return (new_handle_process(pid, h as uintptr), nil)
}

function init() {
    let cmd = windows::utf16_ptr_to_string(syscall::get_command_line())
    if cmd.length() == 0 {
        let (arg0, _) = executable()
        args = [arg0]
    } else {
        args = command_line_to_argv_inner(cmd)
    }
}

//x:linkname append_bs_bytes os.appendBSBytes
// append_bs_bytes appends n '\\' bytes to b and returns the resulting slice.
function append_bs_bytes(mutable b: [byte], mutable n: integer) -> [byte] {
    while n > 0 {
        b = b.appending('\\')
        n -= 1
    }
    return b
}

//x:linkname read_next_arg os.readNextArg
// read_next_arg splits command line string cmd into next
// argument and command line remainder.
function read_next_arg(mutable cmd: string) -> ([byte], string) {
    let mutable b: [byte] = nil
    let mutable inquote: boolean = false
    let mutable nslash: integer = 0
    while cmd.length() > 0 {
        let c = cmd[0]
        when c is {
            ' ' | '\t' => {
                if not inquote {
                    return (append_bs_bytes(b, nslash), cmd[1..])
                }
            }
            '"' => {
                b = append_bs_bytes(b, nslash / 2)
                if nslash % 2 == 0 {
                    if inquote and cmd.length() > 1 and cmd[1] == '"' {
                        b = b.appending(c)
                        cmd = cmd[1..]
                    }
                    inquote = not inquote
                } else {
                    b = b.appending(c)
                }
                nslash = 0
                cmd = cmd[1..]
                continue
            }
            '\\' => {
                nslash += 1
                cmd = cmd[1..]
                continue
            }
        }
        b = append_bs_bytes(b, nslash)
        nslash = 0
        b = b.appending(c)
        cmd = cmd[1..]
    }
    return (append_bs_bytes(b, nslash), "")
}

//x:linkname command_line_to_argv_inner os.commandLineToArgv
// command_line_to_argv_inner splits a command line into individual argument
// strings, following the Windows conventions documented
// at http://daviddeley.com/autohotkey/parameters/parameters.htm#WINARGV
function command_line_to_argv_inner(mutable cmd: string) -> [string] {
    let mutable args: [string] = nil
    while cmd.length() > 0 {
        if cmd[0] == ' ' or cmd[0] == '\t' {
            cmd = cmd[1..]
            continue
        }
        let mutable arg: [byte] = nil
        (arg, cmd) = read_next_arg(cmd)
        args = args.appending(arg as string)
    }
    return args
}

//x:linkname ft_to_duration os.ftToDuration
function ft_to_duration(ft: &syscall::Filetime) -> time::Duration {
    let n = ((ft.high_date_time as int64) << 32) + (ft.low_date_time as int64)
    return ((n * 100) as time::Duration) * time::NANOSECOND
}

function (mutable p: &ProcessState).user_time_inner() -> time::Duration {
    return ft_to_duration(&p.rusage.user_time)
}

function (mutable p: &ProcessState).system_time_inner() -> time::Duration {
    return ft_to_duration(&p.rusage.kernel_time)
}
