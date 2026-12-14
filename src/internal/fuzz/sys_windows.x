// Copyright 2020 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/internal/fuzz/sys_windows.go
module fuzz

import fmt
import os
import os.exec
import syscall
import unsafe

struct SharedMemSys {
    map_obj: syscall::Handle,
}

function shared_mem_map_file(mutable f: &os::File, size: integer, remove_on_close: boolean) -> (&SharedMem, Error) {
    let mutable err: Error = nil
    defer function() {
        if err != nil {
            err = fmt::errorf("mapping temporary file %s: %w", f.name(), err)
        }
    }()
    let mutable map_obj: syscall::Handle = 0
    (map_obj, err) = syscall::create_file_mapping(f.fd() as syscall::Handle, nil, syscall::PAGE_READWRITE, 0, 0, nil)
    if err != nil {
        return (nil, err)
    }
    let access = (syscall::FILE_MAP_READ | syscall::FILE_MAP_WRITE) as uint32
    let mutable addr: uintptr = 0
    (addr, err) = syscall::map_view_of_file(map_obj, access, 0, 0, size as uintptr)
    if err != nil {
        syscall::close_handle(map_obj)
        return (nil, err)
    }
    let region = unsafe::slice(addr as unsafe::Pointer as &byte, size)
    return (&SharedMem { f: f, region: region, remove_on_close: remove_on_close, sys: SharedMemSys { map_obj: map_obj } }, nil)
}

// SharedMem.close unmaps the shared memory and closes the temporary file. If this
// sharedMem was created with sharedMemTempFile, Close also removes the file.
export function (mutable m: &SharedMem).close() -> Error {
    let mutable errs: [Error] = nil
    errs = errs.appending_all([syscall::unmap_view_of_file((&m.region[0]) as unsafe::Pointer as uintptr), syscall::close_handle(m.sys.map_obj), m.f.close()])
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
function set_worker_comm(mutable cmd: &exec::Cmd, mutable comm: WorkerComm) {
    let mutable mem = comm.mem_mu.receive()
    let mem_fd = mem.f.fd()
    comm.mem_mu.send(mem)
    syscall::set_handle_information(comm.fuzz_in.fd() as syscall::Handle, syscall::HANDLE_FLAG_INHERIT, 1)
    syscall::set_handle_information(comm.fuzz_out.fd() as syscall::Handle, syscall::HANDLE_FLAG_INHERIT, 1)
    syscall::set_handle_information(mem_fd as syscall::Handle, syscall::HANDLE_FLAG_INHERIT, 1)
    cmd.env = cmd.env.appending(fmt::sprintf("GO_TEST_FUZZ_WORKER_HANDLES=%x,%x,%x", comm.fuzz_in.fd(), comm.fuzz_out.fd(), mem_fd))
    cmd.sys_proc_attr = &syscall::SysProcAttr { additional_inherited_handles: [comm.fuzz_in.fd() as syscall::Handle, comm.fuzz_out.fd() as syscall::Handle, mem_fd as syscall::Handle] }
}

// get_worker_comm returns communication channels in the worker process.
function get_worker_comm() -> (WorkerComm, Error) {
    let mutable err: Error = nil
    let v = os::getenv("GO_TEST_FUZZ_WORKER_HANDLES")
    if v == "" {
        return (WorkerComm {}, fmt::errorf("GO_TEST_FUZZ_WORKER_HANDLES not set"))
    }
    let mutable fuzz_in_fd: uintptr = 0
    let mutable fuzz_out_fd: uintptr = 0
    let mutable mem_file_fd: uintptr = 0
    {
        let (_, err) = fmt::sscanf(v, "%x,%x,%x", &fuzz_in_fd, &fuzz_out_fd, &mem_file_fd)
        if err != nil {
            return (WorkerComm {}, fmt::errorf("parsing GO_TEST_FUZZ_WORKER_HANDLES=%s: %v", v, err))
        }
    }
    let fuzz_in = os::new_file(fuzz_in_fd, "fuzz_in")
    let fuzz_out = os::new_file(fuzz_out_fd, "fuzz_out")
    let mutable mem_file = os::new_file(mem_file_fd, "fuzz_mem")
    let mutable fi: os::FileInfo = nil
    (fi, err) = mem_file.stat()
    if err != nil {
        return (WorkerComm {}, fmt::errorf("worker checking temp file size: %w", err))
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

function is_interrupt_error(err: Error) -> boolean {
    return false
}

// termination_signal returns -1 and false because Windows doesn't have signals.
function termination_signal(err: Error) -> (os::Signal, boolean) {
    return ((-1) as syscall::Signal, false)
}

// is_crash_signal is not implemented because Windows doesn't have signals.
function is_crash_signal(signal: os::Signal) -> boolean {
    panic("not implemented: no signals on windows")
}
