// Copyright 2020 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
//go:build darwin || freebsd || linux || openbsd

// Translated from go1.27.5 src/internal/fuzz/sys_posix.go
module fuzz

import fmt
import os
import os.exec
import syscall

struct SharedMemSys {}

function shared_mem_map_file(mutable f: &os::File, size: integer, remove_on_close: boolean) -> (&SharedMem, Error) {
    let prot = syscall::PROT_READ | syscall::PROT_WRITE
    let flags = syscall::MAP_FILE | syscall::MAP_SHARED
    let (region, err) = syscall::mmap(f.fd() as integer, 0, size, prot, flags)
    if err != nil {
        return (nil, err)
    }
    return (&SharedMem { f: f, region: region, remove_on_close: remove_on_close }, nil)
}

// SharedMem.close unmaps the shared memory and closes the temporary file. If this
// sharedMem was created with sharedMemTempFile, Close also removes the file.
export function (mutable m: &SharedMem).close() -> Error {
    let mutable errs: [Error] = nil
    errs = errs.appending_all([syscall::munmap(m.region), m.f.close()])
    if m.remove_on_close {
        errs = errs.appending(os::remove(m.f.name()))
    }
    for err in errs {
        if err != nil {
            return err
        }
    }
    return nil
}

// set_worker_comm configures communication channels on the cmd that will
// run a worker process.
function set_worker_comm(mutable cmd: &exec::Cmd, comm: WorkerComm) {
    let mem = comm.mem_mu.receive()
    let mem_file = mem.f
    comm.mem_mu.send(mem)
    cmd.extra_files = [comm.fuzz_in, comm.fuzz_out, mem_file]
}

// get_worker_comm returns communication channels in the worker process.
function get_worker_comm() -> (WorkerComm, Error) {
    let mutable err: Error = nil
    let fuzz_in = os::new_file(3, "fuzz_in")
    let fuzz_out = os::new_file(4, "fuzz_out")
    let mutable mem_file = os::new_file(5, "fuzz_mem")
    let mutable fi: os::FileInfo = nil
    (fi, err) = mem_file.stat()
    if err != nil {
        return (WorkerComm {}, err)
    }
    let size = fi.size() as integer
    if size as int64 != fi.size() {
        return (WorkerComm {}, fmt::errorf("fuzz temp file exceeds maximum size"))
    }
    let remove_on_close = false
    let mutable mem: &SharedMem = nil
    (mem, err) = shared_mem_map_file(mem_file, size, remove_on_close)
    if err != nil {
        return (WorkerComm {}, err)
    }
    let mem_mu = Channel<&SharedMem>::new(1)
    mem_mu.send(mem)
    return (WorkerComm { fuzz_in: fuzz_in, fuzz_out: fuzz_out, mem_mu: mem_mu }, nil)
}

// is_interrupt_error returns whether an error was returned by a process that
// was terminated by an interrupt signal (SIGINT).
function is_interrupt_error(err: Error) -> boolean {
    let (mutable exit_err, ok) = try_as<&exec::ExitError>(err)
    if not ok or exit_err.process_state.exit_code() >= 0 {
        return false
    }
    let status = assert_as<syscall::WaitStatus>(exit_err.process_state.sys())
    return status.signal() == syscall::SIGINT
}

// termination_signal checks if err is an exec.ExitError with a signal status.
// If it is, terminationSignal returns the signal and true.
// If not, -1 and false.
function termination_signal(err: Error) -> (os::Signal, boolean) {
    let (mutable exit_err, ok) = try_as<&exec::ExitError>(err)
    if not ok or exit_err.process_state.exit_code() >= 0 {
        return ((-1) as syscall::Signal, false)
    }
    let status = assert_as<syscall::WaitStatus>(exit_err.process_state.sys())
    return (status.signal(), status.signaled())
}

// is_crash_signal returns whether a signal was likely to have been caused by an
// error in the program that received it, triggered by a fuzz input. For
// example, SIGSEGV would be received after a nil pointer dereference.
// Other signals like SIGKILL or SIGHUP are more likely to have been sent by
// another process, and we shouldn't record a crasher if the worker process
// receives one of these.
// Note that Go installs its own signal handlers on startup, so some of these
// signals may only be received if signal handlers are changed. For example,
// SIGSEGV is normally transformed into a panic that causes the process to exit
// with status 2 if not recovered, which we handle as a crash.
function is_crash_signal(signal: os::Signal) -> boolean {
    when signal is {
        syscall::SIGILL | syscall::SIGTRAP | syscall::SIGABRT | syscall::SIGBUS | syscall::SIGFPE | syscall::SIGSEGV | syscall::SIGPIPE => {
            return true
        }
        _ => {
            return false
        }
    }
}
