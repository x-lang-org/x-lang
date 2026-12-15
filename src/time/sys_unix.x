// Copyright 2011 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
//x:build unix || (js && wasm) || wasip1

// X 0.0.2 — src/time/sys_unix.x
module time

import errors
import runtime
import syscall
import unsafe as _

//x:linkname interrupt_inner time.interrupt
// for testing: whatever interrupts a sleep
function interrupt_inner() {
    if runtime::GOOS != "wasip1" {
        syscall::kill(syscall::getpid(), syscall::SIGCHLD)
    }
}

function open(name: string) -> (uintptr, Error) {
    let (fd, err) = syscall::open(name, syscall::O_RDONLY, 0)
    if err != nil {
        return (0, err)
    }
    return (fd as uintptr, nil)
}

function read(fd: uintptr, buf: [byte]) -> (integer, Error) {
    return syscall::read(fd as integer, buf)
}

function closefd(fd: uintptr) {
    syscall::close(fd as integer)
}

function preadn(fd: uintptr, mutable buf: [byte], off: integer) -> Error {
    let mutable whence = SEEK_START
    if off < 0 {
        whence = SEEK_END
    }
    {
        let (_, err) = syscall::seek(fd as integer, off as int64, whence)
        if err != nil {
            return err
        }
    }
    while buf.length() > 0 {
        let (m, err) = syscall::read(fd as integer, buf)
        if m <= 0 {
            if err == nil {
                return errors::new("short read")
            }
            return err
        }
        buf = buf[m..]
    }
    return nil
}
