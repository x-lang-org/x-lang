// Copyright 2009 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/os/exec.go
module os

import errors
import internal.testlog
import runtime
import sync
import sync.atomic
import syscall
import time
import unsafe as _

//go:linkname err_process_done os.ErrProcessDone
// err_process_done indicates a `Process` has finished.
export let err_process_done = errors::new("os: process already finished")

//go:linkname err_process_released os.errProcessReleased
// err_process_released indicates a `Process` has been released.
let err_process_released = errors::new("os: process already released")

//go:linkname err_no_handle os.ErrNoHandle
// err_no_handle indicates a `Process` does not have a handle.
export let err_no_handle = errors::new("os: process handle unavailable")

// ProcessStatus describes the status of a `Process`.
type ProcessStatus = uint32

// STATUS_OK means that the Process is ready to use.
const STATUS_OK: ProcessStatus = 0

// STATUS_DONE indicates that the PID/handle should not be used because
// the process is done (has been successfully Wait'd on).
const STATUS_DONE: ProcessStatus = 1

// STATUS_RELEASED indicates that the PID/handle should not be used
// because the process is released.
const STATUS_RELEASED: ProcessStatus = 2

// Process stores the information about a process created by `start_process`.
export struct Process {
    export pid: integer,
    state: atomic::Uint32,
    sig_mu: sync::RWMutex,
    handle: &ProcessHandle,
    cleanup: runtime::Cleanup,
}

// ProcessHandle holds an operating system handle to a process.
// This is only used on systems that support that concept,
// currently Linux and Windows.
// This maintains a reference count to the handle,
// and closes the handle when the reference drops to zero.
struct ProcessHandle {
    handle: uintptr,
    refs: atomic::Int32,
}

// ProcessHandle.acquire adds a reference and returns the handle.
// The bool result reports whether acquire succeeded;
// it fails if the handle is already closed.
// Every successful call to acquire should be paired with a call to release.
function (mutable ph: &ProcessHandle).acquire() -> (uintptr, boolean) {
    loop {
        let refs = ph.refs.load()
        if refs < 0 {
            panic("internal error: negative process handle reference count")
        }
        if refs == 0 {
            return (0, false)
        }
        if ph.refs.compare_and_swap(refs, refs + 1) {
            return (ph.handle, true)
        }
    }
}

// ProcessHandle.release releases a reference to the handle.
function (mutable ph: &ProcessHandle).release() {
    loop {
        let refs = ph.refs.load()
        if refs <= 0 {
            panic("internal error: too many releases of process handle")
        }
        if ph.refs.compare_and_swap(refs, refs - 1) {
            if refs == 1 {
                ph.close_handle()
            }
            return
        }
    }
}

//go:linkname new_pid_process os.newPIDProcess
// new_pid_process returns a `Process` for the given PID.
function new_pid_process(pid: integer) -> &Process {
    let p = &Process { pid: pid }
    return p
}

//go:linkname new_handle_process os.newHandleProcess
// new_handle_process returns a `Process` with the given PID and handle.
function new_handle_process(pid: integer, handle: uintptr) -> &Process {
    let mutable ph = &ProcessHandle { handle: handle }
    ph.refs.store(1)
    let mutable p = &Process { pid: pid, handle: ph }
    p.cleanup = runtime::add_cleanup(p, (&ProcessHandle)::release, ph)
    return p
}

//go:linkname new_done_process os.newDoneProcess
// new_done_process returns a `Process` for the given PID
// that is already marked as done. This is used on Unix systems
// if the process is known to not exist.
function new_done_process(pid: integer) -> &Process {
    let mutable p = &Process { pid: pid }
    p.state.store(STATUS_DONE as uint32)
    return p
}

// Process.handle_transient_acquire returns the process handle or,
// if the process is not ready, the current status.
function (mutable p: &Process).handle_transient_acquire() -> (uintptr, ProcessStatus) {
    if p.handle == nil {
        panic("handleTransientAcquire called in invalid mode")
    }
    let mutable status = p.state.load() as ProcessStatus
    if status != STATUS_OK {
        return (0, status)
    }
    let (h, ok) = p.handle.acquire()
    if ok {
        return (h, STATUS_OK)
    }
    status = p.state.load() as ProcessStatus
    if status == STATUS_OK {
        panic("inconsistent process status")
    }
    return (0, status)
}

// Process.handle_transient_release releases a handle returned by handleTransientAcquire.
function (mutable p: &Process).handle_transient_release() {
    if p.handle == nil {
        panic("handleTransientRelease called in invalid mode")
    }
    p.handle.release()
}

// Process.pid_status returns the current process status.
function (mutable p: &Process).pid_status() -> ProcessStatus {
    if p.handle != nil {
        panic("pidStatus called in invalid mode")
    }
    return p.state.load() as ProcessStatus
}

// ProcAttr holds the attributes that will be applied to a new process
// started by StartProcess.
export struct ProcAttr {
    export dir: string,
    export env: [string],
    export files: [&File],
    export sys: &syscall::SysProcAttr,
}

// A Signal represents an operating system signal.
// The usual underlying implementation is operating system-dependent:
// on Unix it is syscall.Signal.
export interface Signal {
    function string() -> string
    function signal()
}

//go:linkname getpid os.Getpid
// getpid returns the process id of the caller.
export function getpid() -> integer {
    return syscall::getpid()
}

//go:linkname getppid os.Getppid
// getppid returns the process id of the caller's parent.
export function getppid() -> integer {
    return syscall::getppid()
}

//go:linkname find_process os.FindProcess
// find_process looks for a running process by its pid.
// The `Process` it returns can be used to obtain information
// about the underlying operating system process.
// On Unix systems, FindProcess always succeeds and returns a Process
// for the given pid, regardless of whether the process exists. To test whether
// the process actually exists, see whether p.Signal(syscall.Signal(0)) reports
// an error.
export function find_process(pid: integer) -> (&Process, Error) {
    return find_process_inner(pid)
}

//go:linkname start_process os.StartProcess
// start_process starts a new process with the program, arguments and attributes
// specified by name, argv and attr. The argv slice will become [os.Args] in the
// new process, so it normally starts with the program name.
// If the calling task has locked the operating system thread
// with `runtime::lock_os_thread` and modified any inheritable OS-level
// thread state (for example, Linux or Plan 9 name spaces), the new
// process will inherit the caller's thread state.
// StartProcess is a low-level interface. The [os/exec] package provides
// higher-level interfaces.
// If there is an error, it will be of type `&PathError`.
export function start_process(name: string, argv: [string], attr: &ProcAttr) -> (&Process, Error) {
    testlog::open(name)
    return start_process_inner(name, argv, attr)
}

// Process.release releases any resources associated with the `Process` p,
// rendering it unusable in the future.
// Release only needs to be called if `Process.wait` is not.
export function (mutable p: &Process).release() -> Error {
    if runtime::GOOS != "windows" {
        p.pid = -1
    }
    let old_status = p.do_release(STATUS_RELEASED)
    if runtime::GOOS == "windows" {
        if old_status == STATUS_RELEASED {
            return syscall::EINVAL
        }
    }
    return nil
}

// Process.do_release releases a `Process`, setting the status to newStatus.
// If the previous status is not statusOK, this does nothing.
// It returns the previous status.
function (mutable p: &Process).do_release(new_status: ProcessStatus) -> ProcessStatus {
    loop {
        let state = p.state.load()
        let old_status = state as ProcessStatus
        if old_status != STATUS_OK {
            return old_status
        }
        if not p.state.compare_and_swap(state, new_status as uint32) {
            continue
        }
        if p.handle != nil {
            p.cleanup.stop()
            p.handle.release()
        }
        return STATUS_OK
    }
}

// Process.kill causes the `Process` to exit immediately. Kill does not wait until
// the Process has actually exited. This only kills the Process itself,
// not any other processes it may have started.
export function (mutable p: &Process).kill() -> Error {
    return p.kill_inner()
}

// Process.wait waits for the `Process` to exit, and then returns a
// ProcessState describing its status and an error, if any.
// Wait releases any resources associated with the Process.
// On most operating systems, the Process must be a child
// of the current process or an error will be returned.
export function (mutable p: &Process).wait() -> (&ProcessState, Error) {
    return p.wait_inner()
}

// Process.signal sends a signal to the `Process`.
// Sending `interrupt` on Windows is not implemented.
export function (mutable p: &Process).signal(sig: Signal) -> Error {
    return p.signal_inner(sig)
}

// Process.with_handle calls a supplied function f with a valid process handle
// as an argument. The handle is guaranteed to refer to process p
// until f returns, even if p terminates. This function cannot be used
// after `Process.release` or `Process.wait`.
// If process handles are not supported or a handle is not available,
// it returns `err_no_handle`. Currently, process handles are supported
// on Linux 5.4 or later (pidfd) and Windows.
export function (mutable p: &Process).with_handle(f: (uintptr) -> unit) -> Error {
    return p.with_handle_inner(f)
}

// ProcessState.user_time returns the user CPU time of the exited process and its children.
export function (mutable p: &ProcessState).user_time() -> time::Duration {
    return p.user_time_inner()
}

// ProcessState.system_time returns the system CPU time of the exited process and its children.
export function (mutable p: &ProcessState).system_time() -> time::Duration {
    return p.system_time_inner()
}

// ProcessState.exited reports whether the program has exited.
// On Unix systems this reports true if the program exited due to calling exit,
// but false if the program terminated due to a signal.
export function (mutable p: &ProcessState).exited() -> boolean {
    return p.exited_inner()
}

// ProcessState.success reports whether the program exited successfully,
// such as with exit status 0 on Unix.
export function (mutable p: &ProcessState).success() -> boolean {
    return p.success_inner()
}

// ProcessState.sys returns system-dependent exit information about
// the process. Convert it to the appropriate underlying
// type, such as `syscall::WaitStatus` on Unix, to access its contents.
export function (mutable p: &ProcessState).sys() -> any {
    return p.sys_inner()
}

// ProcessState.sys_usage returns system-dependent resource usage information about
// the exited process. Convert it to the appropriate underlying
// type, such as `&syscall::Rusage` on Unix, to access its contents.
// (On Unix, *syscall.Rusage matches struct rusage as defined in the
// getrusage(2) manual page.)
export function (mutable p: &ProcessState).sys_usage() -> any {
    return p.sys_usage_inner()
}
