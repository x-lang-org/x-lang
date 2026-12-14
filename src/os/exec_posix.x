// Copyright 2009 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
//go:build unix || (js && wasm) || wasip1 || windows

// Translated from go1.27.5 src/os/exec_posix.go
module os

import internal.strconv
import internal.syscall.execenv
import runtime
import syscall
import unsafe as _

//go:linkname interrupt os.Interrupt
export let interrupt: Signal = syscall::SIGINT

//go:linkname kill os.Kill
export let kill: Signal = syscall::SIGKILL

//go:linkname start_process_inner os.startProcess
function start_process_inner(name: string, argv: [string], attr: &ProcAttr) -> (&Process, Error) {
    let mutable err: Error = nil
    if attr != nil and attr.sys == nil and attr.dir != "" {
        {
            let (_, err) = stat(attr.dir)
            if err != nil {
                let mutable pe = assert_as<&PathError>(err)
                pe.op = "chdir"
                return (nil, pe)
            }
        }
    }
    let (attr_sys, should_dup_pidfd) = ensure_pidfd(attr.sys)
    let mutable sysattr = &syscall::ProcAttr { dir: attr.dir, env: attr.env, sys: attr_sys }
    if sysattr.env == nil {
        (sysattr.env, err) = execenv::default(sysattr.sys)
        if err != nil {
            return (nil, err)
        }
    }
    sysattr.files = ([uintptr])::with_capacity(attr.files.length())
    for f in attr.files {
        sysattr.files = sysattr.files.appending(f.fd())
    }
    let (pid, mutable h, e) = syscall::start_process(name, argv, sysattr)
    runtime::keep_alive(attr)
    if e != nil {
        return (nil, &PathError { op: "fork/exec", path: name, err: e })
    }
    if runtime::GOOS != "windows" {
        let mutable ok: boolean = false
        (h, ok) = get_pidfd(sysattr.sys, should_dup_pidfd)
        if not ok {
            return (new_pid_process(pid), nil)
        }
    }
    return (new_handle_process(pid, h), nil)
}

function (mutable p: &Process).kill_inner() -> Error {
    return p.signal(kill)
}

function (mutable p: &Process).with_handle_inner(f: (uintptr) -> unit) -> Error {
    if p.handle == nil {
        return err_no_handle
    }
    let (handle, status) = p.handle_transient_acquire()
    when status is {
        STATUS_DONE => {
            return err_process_done
        }
        STATUS_RELEASED => {
            return err_process_released
        }
    }
    defer p.handle_transient_release()
    f(handle)
    return nil
}

// ProcessState stores information about a process, as reported by Wait.
export struct ProcessState {
    pid_field: integer,
    status: syscall::WaitStatus,
    rusage: &syscall::Rusage,
}

// ProcessState.pid returns the process id of the exited process.
export function (p: &ProcessState).pid() -> integer {
    return p.pid_field
}

function (p: &ProcessState).exited_inner() -> boolean {
    return p.status.exited()
}

function (p: &ProcessState).success_inner() -> boolean {
    return p.status.exit_status() == 0
}

function (p: &ProcessState).sys_inner() -> any {
    return p.status
}

function (p: &ProcessState).sys_usage_inner() -> any {
    return p.rusage
}

export function (mutable p: &ProcessState).string() -> string {
    if p == nil {
        return "<nil>"
    }
    let status = assert_as<syscall::WaitStatus>(p.sys())
    let mutable res = ""
    when {
        status.exited() => {
            let code = status.exit_status()
            if runtime::GOOS == "windows" and code as uint >= 1 << 16 {
                res = "exit status 0x" + strconv::format_uint(code as uint64, 16)
            } else {
                res = "exit status " + strconv::itoa(code)
            }
        }
        status.signaled() => {
            res = "signal: " + status.signal().string()
        }
        status.stopped() => {
            res = "stop signal: " + status.stop_signal().string()
            if status.stop_signal() == syscall::SIGTRAP and status.trap_cause() != 0 {
                res += " (trap " + strconv::itoa(status.trap_cause()) + ")"
            }
        }
        status.continued() => {
            res = "continued"
        }
    }
    if status.core_dump() {
        res += " (core dumped)"
    }
    return res
}

// ProcessState.exit_code returns the exit code of the exited process, or -1
// if the process hasn't exited or was terminated by a signal.
export function (p: &ProcessState).exit_code() -> integer {
    if p == nil {
        return -1
    }
    return p.status.exit_status()
}
