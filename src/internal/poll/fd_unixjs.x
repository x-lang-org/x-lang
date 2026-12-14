// Copyright 2023 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
//go:build unix || (js && wasm)

// Translated from go1.27.5 src/internal/poll/fd_unixjs.go
module poll

import syscall
import unsafe as _

export struct SysFile {
    iovecs: &[syscall::Iovec],
}

function (s: &SysFile).init() {
}

function (s: &SysFile).destroy(fd: integer) -> Error {
    return close_func(fd)
}

//go:linkname dup_close_on_exec_old internal/poll.dupCloseOnExecOld
// dup_close_on_exec_old is the traditional way to dup an fd and
// set its O_CLOEXEC bit, using two system calls.
function dup_close_on_exec_old(fd: integer) -> (integer, string, Error) {
    syscall::fork_lock.r_lock()
    defer syscall::fork_lock.r_unlock()
    let (newfd, err) = syscall::dup(fd)
    if err != nil {
        return (-1, "dup", err)
    }
    syscall::close_on_exec(newfd)
    return (newfd, "", nil)
}

// FD.fchdir wraps syscall.Fchdir.
export function (mutable fd: &FD).fchdir() -> Error {
    {
        let err = fd.incref()
        if err != nil {
            return err
        }
    }
    defer fd.decref()
    return syscall::fchdir(fd.sysfd)
}

// FD.read_dirent wraps syscall.ReadDirent.
// We treat this like an ordinary system call rather than a call
// that tries to fill the buffer.
export function (mutable fd: &FD).read_dirent(buf: [byte]) -> (integer, Error) {
    {
        let err = fd.incref()
        if err != nil {
            return (0, err)
        }
    }
    defer fd.decref()
    loop {
        let (mutable n, mutable err) = ignoring_eintrio(syscall::read_dirent, fd.sysfd, buf)
        if err != nil {
            n = 0
            if err == syscall::EAGAIN and fd.pd.pollable() {
                {
                    err = fd.pd.wait_read(fd.is_file)
                    if err == nil {
                        continue
                    }
                }
            }
        }
        return (n, err)
    }
}

// FD.seek wraps syscall.Seek.
export function (mutable fd: &FD).seek(offset: int64, whence: integer) -> (int64, Error) {
    {
        let err = fd.incref()
        if err != nil {
            return (0, err)
        }
    }
    defer fd.decref()
    return syscall::seek(fd.sysfd, offset, whence)
}
