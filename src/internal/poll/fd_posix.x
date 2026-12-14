// Copyright 2009 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
//go:build unix || (js && wasm) || wasip1 || windows

// Translated from go1.27.5 src/internal/poll/fd_posix.go
module poll

import io
import syscall
import unsafe as _

// FD.eof_error returns io.EOF when fd is available for reading end of
// file.
function (fd: &FD).eof_error(n: integer, err: Error) -> Error {
    if n == 0 and err == nil and fd.zero_read_is_eof {
        return io::eof
    }
    return err
}

// FD.shutdown wraps syscall.Shutdown.
export function (mutable fd: &FD).shutdown(how: integer) -> Error {
    {
        let err = fd.incref()
        if err != nil {
            return err
        }
    }
    defer fd.decref()
    return syscall::shutdown(fd.sysfd, how)
}

// FD.fchown wraps syscall.Fchown.
export function (mutable fd: &FD).fchown(uid: integer, gid: integer) -> Error {
    {
        let err = fd.incref()
        if err != nil {
            return err
        }
    }
    defer fd.decref()
    return ignoring_eintr(function() -> Error {
        return syscall::fchown(fd.sysfd, uid, gid)
    })
}

// FD.ftruncate wraps syscall.Ftruncate.
export function (mutable fd: &FD).ftruncate(size: int64) -> Error {
    {
        let err = fd.incref()
        if err != nil {
            return err
        }
    }
    defer fd.decref()
    return ignoring_eintr(function() -> Error {
        return syscall::ftruncate(fd.sysfd, size)
    })
}

// FD.raw_control invokes the user-defined function f for a non-IO
// operation.
export function (mutable fd: &FD).raw_control(f: (uintptr) -> unit) -> Error {
    {
        let err = fd.incref()
        if err != nil {
            return err
        }
    }
    defer fd.decref()
    f(fd.sysfd as uintptr)
    return nil
}

//go:linkname ignoring_eintr internal/poll.ignoringEINTR
// ignoring_eintr makes a function call and repeats it if it returns
// an EINTR error. This appears to be required even though we install all
// signal handlers with SA_RESTART: see #22838, #38033, #38836, #40846.
// Also #20400 and #36644 are issues in which a signal handler is
// installed without setting SA_RESTART. None of these are the common case,
// but there are enough of them that it seems that we can't avoid
// an EINTR loop.
function ignoring_eintr(fn: () -> Error) -> Error {
    loop {
        let err = fn()
        if err != syscall::EINTR {
            return err
        }
    }
}

// ignoring_eintr2 is ignoringEINTR, but returning an additional value.
function ignoring_eintr2<T>(fn: () -> (T, Error)) -> (T, Error) {
    loop {
        let (v, err) = fn()
        if err != syscall::EINTR {
            return (v, err)
        }
    }
}
