// Copyright 2009 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/os/exec_plan9.go
module os

import internal.strconv
import syscall
import time
import unsafe as _

//go:linkname interrupt os.Interrupt
export let interrupt: Signal = "interrupt" as syscall::Note

//go:linkname kill os.Kill
export let kill: Signal = "kill" as syscall::Note

//go:linkname start_process_inner os.startProcess
function start_process_inner(name: string, argv: [string], attr: &ProcAttr) -> (&Process, Error) {
    let mutable sysattr = &syscall::ProcAttr { dir: attr.dir, env: attr.env, sys: attr.sys }
    sysattr.files = ([uintptr])::with_capacity(attr.files.length())
    for f in attr.files {
        sysattr.files = sysattr.files.appending(f.fd())
    }
    let (pid, _, e) = syscall::start_process(name, argv, sysattr)
    if e != nil {
        return (nil, &PathError { op: "fork/exec", path: name, err: e })
    }
    return (new_pid_process(pid), nil)
}

function (p: &Process).write_proc_file(file: string, data: string) -> Error {
    let (mutable f, mutable e) = open_file("/proc/" + strconv::itoa(p.pid) + "/" + file, O_WRONLY, 0)
    if e != nil {
        return e
    }
    defer f.close()
    (_, e) = f.write(data as [byte])
    return e
}

function (mutable p: &Process).signal_inner(sig: Signal) -> Error {
    when p.pid_status() is {
        STATUS_DONE => {
            return err_process_done
        }
        STATUS_RELEASED => {
            return syscall::enoent
        }
    }
    {
        let e = p.write_proc_file("note", sig.string())
        if e != nil {
            return new_syscall_error("signal", e)
        }
    }
    return nil
}

function (mutable p: &Process).kill_inner() -> Error {
    return p.signal_inner(kill)
}

function (mutable p: &Process).wait_inner() -> (&ProcessState, Error) {
    let mutable ps: &ProcessState = nil
    let mutable err: Error = nil
    let mutable waitmsg = syscall::Waitmsg {}
    when p.pid_status() is {
        STATUS_RELEASED => {
            return (nil, err_invalid)
        }
    }
    err = syscall::wait_process(p.pid, &waitmsg)
    if err != nil {
        return (nil, new_syscall_error("wait", err))
    }
    p.do_release(STATUS_DONE)
    ps = &ProcessState { pid_field: waitmsg.pid, status: &waitmsg }
    return (ps, nil)
}

function (p: &Process).with_handle_inner(_: (uintptr) -> unit) -> Error {
    return err_no_handle
}

//go:linkname find_process_inner os.findProcess
function find_process_inner(pid: integer) -> (&Process, Error) {
    return (new_pid_process(pid), nil)
}

// ProcessState stores information about a process, as reported by Wait.
export struct ProcessState {
    pid_field: integer,
    status: &syscall::Waitmsg,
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
    return p.status
}

function (p: &ProcessState).user_time_inner() -> time::Duration {
    return (p.status.time[0] as time::Duration) * time::MILLISECOND
}

function (p: &ProcessState).system_time_inner() -> time::Duration {
    return (p.status.time[1] as time::Duration) * time::MILLISECOND
}

export function (p: &ProcessState).string() -> string {
    if p == nil {
        return "<nil>"
    }
    return "exit status: " + p.status.msg
}

// ProcessState.exit_code returns the exit code of the exited process, or -1
// if the process hasn't exited or was terminated by a signal.
export function (p: &ProcessState).exit_code() -> integer {
    if p == nil {
        return -1
    }
    return p.status.exit_status()
}
