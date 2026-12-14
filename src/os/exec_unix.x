// Copyright 2009 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
//go:build unix || (js && wasm) || wasip1

// Translated from go1.27.5 src/os/exec_unix.go
module os

import errors
import syscall
import time
import unsafe as _

// Special values for Process.Pid.
const PID_UNSET = 0

const PID_RELEASED = -1

function (mutable p: &Process).wait_inner() -> (&ProcessState, Error) {
    if p.handle != nil {
        return p.pidfd_wait()
    } else {
        return p.pid_wait()
    }
}

function (mutable p: &Process).pid_wait() -> (&ProcessState, Error) {
    when p.pid_status() is {
        STATUS_RELEASED => {
            return (nil, syscall::EINVAL)
        }
    }
    let (ready, mutable err) = p.block_until_waitable()
    if err != nil {
        return (nil, err)
    }
    if ready {
        p.do_release(STATUS_DONE)
        p.sig_mu.lock()
        p.sig_mu.unlock()
    }
    let mutable status: syscall::WaitStatus = 0
    let mutable rusage = syscall::Rusage {}
    let mutable pid1: integer = 0
    (pid1, err) = ignoring_eintr2(function() -> (integer, Error) {
        return syscall::wait4(p.pid, &status, 0, &rusage)
    })
    if err != nil {
        return (nil, new_syscall_error("wait", err))
    }
    p.do_release(STATUS_DONE)
    return (&ProcessState { pid_field: pid1, status: status, rusage: &rusage }, nil)
}

function (mutable p: &Process).signal_inner(sig: Signal) -> Error {
    let (s, ok) = try_as<syscall::Signal>(sig)
    if not ok {
        return errors::new("os: unsupported signal type")
    }
    if p.handle != nil {
        return p.pidfd_send_signal(s)
    } else {
        return p.pid_signal(s)
    }
}

function (mutable p: &Process).pid_signal(s: syscall::Signal) -> Error {
    if p.pid == PID_RELEASED {
        return err_process_released
    }
    if p.pid == PID_UNSET {
        return errors::new("os: process not initialized")
    }
    p.sig_mu.r_lock()
    defer p.sig_mu.r_unlock()
    when p.pid_status() is {
        STATUS_DONE => {
            return err_process_done
        }
        STATUS_RELEASED => {
            return err_process_released
        }
    }
    return convert_esrch(syscall::kill(p.pid, s))
}

//go:linkname convert_esrch os.convertESRCH
function convert_esrch(err: Error) -> Error {
    if err == syscall::ESRCH {
        return err_process_done
    }
    return err
}

//go:linkname find_process_inner os.findProcess
function find_process_inner(pid: integer) -> (&Process, Error) {
    let mutable err: Error = nil
    let mutable h: uintptr = 0
    (h, err) = pidfd_find(pid)
    if err == err_process_done {
        return (new_done_process(pid), nil)
    } else if err != nil {
        return (new_pid_process(pid), nil)
    }
    return (new_handle_process(pid, h), nil)
}

function (mutable p: &ProcessState).user_time_inner() -> time::Duration {
    return (p.rusage.utime.nano() as time::Duration) * time::NANOSECOND
}

function (mutable p: &ProcessState).system_time_inner() -> time::Duration {
    return (p.rusage.stime.nano() as time::Duration) * time::NANOSECOND
}
