// Copyright 2011 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.3 — src/time/sys_windows.x
module time

import errors
import syscall
import unsafe as _

//x:linkname interrupt_inner time.interrupt
// for testing: whatever interrupts a sleep
function interrupt_inner() {
}

function open(name: string) -> (uintptr, Error) {
    let (fd, mutable err) = syscall::open(name, syscall::O_RDONLY, 0)
    if err != nil {
        if err == syscall::ERROR_PATH_NOT_FOUND {
            err = syscall::ENOENT
        }
        return (0, err)
    }
    return (fd as uintptr, nil)
}

function read(fd: uintptr, buf: [byte]) -> (integer, Error) {
    return syscall::read(fd as syscall::Handle, buf)
}

function closefd(fd: uintptr) {
    syscall::close(fd as syscall::Handle)
}

function preadn(fd: uintptr, mutable buf: [byte], off: integer) -> Error {
    let mutable whence = SEEK_START
    if off < 0 {
        whence = SEEK_END
    }
    {
        let (_, err) = syscall::seek(fd as syscall::Handle, off as int64, whence)
        if err != nil {
            return err
        }
    }
    while buf.length() > 0 {
        let (m, err) = syscall::read(fd as syscall::Handle, buf)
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
