// Copyright 2009 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/internal/poll/fd_plan9.go
module poll

import errors
import internal.stringslite
import io
import sync
import syscall
import time
import unsafe as _

export struct FD {
    fdmu: FdMutex,
    export destroy: () -> unit,
    rmu: sync::Mutex,
    wmu: sync::Mutex,
    raio: &AsyncIO,
    waio: &AsyncIO,
    rtimer: &time::Timer,
    wtimer: &time::Timer,
    rtimedout: boolean,
    wtimedout: boolean,
    is_file: boolean,
}

// We need this to close out a file descriptor when it is unlocked,
// but the real implementation has to live in the net package because
// it uses os.File's.
function (fd: &FD).destroy_inner() -> Error {
    if fd.destroy != nil {
        fd.destroy()
    }
    return nil
}

// FD.close handles the locking for closing an FD. The real operation
// is in the net package.
export function (mutable fd: &FD).close() -> Error {
    if not fd.fdmu.incref_and_close() {
        return err_closing(fd.is_file)
    }
    return nil
}

// FD.read implements io.Reader.
export function (mutable fd: &FD).read(fn: ([byte]) -> (integer, Error), b: [byte]) -> (integer, Error) {
    {
        let err = fd.read_lock_inner()
        if err != nil {
            return (0, err)
        }
    }
    defer fd.read_unlock_inner()
    if b.length() == 0 {
        return (0, nil)
    }
    fd.rmu.lock()
    if fd.rtimedout {
        fd.rmu.unlock()
        return (0, err_deadline_exceeded)
    }
    fd.raio = new_async_io(fn, b)
    fd.rmu.unlock()
    let (n, mutable err) = fd.raio.wait()
    fd.raio = nil
    if is_hangup(err) {
        err = io::eof
    }
    if is_interrupted(err) {
        err = err_deadline_exceeded
    }
    return (n, err)
}

// FD.write implements io.Writer.
export function (mutable fd: &FD).write(fn: ([byte]) -> (integer, Error), b: [byte]) -> (integer, Error) {
    {
        let err = fd.write_lock()
        if err != nil {
            return (0, err)
        }
    }
    defer fd.write_unlock()
    fd.wmu.lock()
    if fd.wtimedout {
        fd.wmu.unlock()
        return (0, err_deadline_exceeded)
    }
    fd.waio = new_async_io(fn, b)
    fd.wmu.unlock()
    let (n, mutable err) = fd.waio.wait()
    fd.waio = nil
    if is_interrupted(err) {
        err = err_deadline_exceeded
    }
    return (n, err)
}

// FD.set_deadline sets the read and write deadlines associated with fd.
export function (fd: &FD).set_deadline(t: time::Time) -> Error {
    return set_deadline_impl(fd, t, 'r' + 'w')
}

// FD.set_read_deadline sets the read deadline associated with fd.
export function (fd: &FD).set_read_deadline(t: time::Time) -> Error {
    return set_deadline_impl(fd, t, 'r')
}

// FD.set_write_deadline sets the write deadline associated with fd.
export function (fd: &FD).set_write_deadline(t: time::Time) -> Error {
    return set_deadline_impl(fd, t, 'w')
}

//go:linkname set_deadline_impl internal/poll.setDeadlineImpl
function set_deadline_impl(mutable fd: &FD, t: time::Time, mode: integer) -> Error {
    let d = t.sub(time::now())
    if mode == 'r' or mode == 'r' + 'w' {
        fd.rmu.lock()
        defer fd.rmu.unlock()
        if fd.rtimer != nil {
            fd.rtimer.stop()
            fd.rtimer = nil
        }
        fd.rtimedout = false
    }
    if mode == 'w' or mode == 'r' + 'w' {
        fd.wmu.lock()
        defer fd.wmu.unlock()
        if fd.wtimer != nil {
            fd.wtimer.stop()
            fd.wtimer = nil
        }
        fd.wtimedout = false
    }
    if not t.is_zero() and d > 0 {
        if mode == 'r' or mode == 'r' + 'w' {
            let mutable timer: &time::Timer = nil
            timer = time::after_func(d, function() {
                fd.rmu.lock()
                defer fd.rmu.unlock()
                if fd.rtimer != timer {
                    return
                }
                fd.rtimedout = true
                if fd.raio != nil {
                    fd.raio.cancel()
                }
            })
            fd.rtimer = timer
        }
        if mode == 'w' or mode == 'r' + 'w' {
            let mutable timer: &time::Timer = nil
            timer = time::after_func(d, function() {
                fd.wmu.lock()
                defer fd.wmu.unlock()
                if fd.wtimer != timer {
                    return
                }
                fd.wtimedout = true
                if fd.waio != nil {
                    fd.waio.cancel()
                }
            })
            fd.wtimer = timer
        }
    }
    if not t.is_zero() and d <= 0 {
        if mode == 'r' or mode == 'r' + 'w' {
            fd.rtimedout = true
            if fd.raio != nil {
                fd.raio.cancel()
            }
        }
        if mode == 'w' or mode == 'r' + 'w' {
            fd.wtimedout = true
            if fd.waio != nil {
                fd.waio.cancel()
            }
        }
    }
    return nil
}

// FD.read_lock wraps FD.readLock.
export function (mutable fd: &FD).read_lock() -> Error {
    return fd.read_lock_inner()
}

// FD.read_unlock wraps FD.readUnlock.
export function (mutable fd: &FD).read_unlock() {
    fd.read_unlock_inner()
}

//go:linkname is_hangup internal/poll.isHangup
function is_hangup(err: Error) -> boolean {
    return err != nil and stringslite::has_suffix(err.error(), "Hangup")
}

//go:linkname is_interrupted internal/poll.isInterrupted
function is_interrupted(err: Error) -> boolean {
    return err != nil and stringslite::has_suffix(err.error(), "interrupted")
}

//go:linkname is_poll_descriptor internal/poll.IsPollDescriptor
// is_poll_descriptor reports whether fd is the descriptor being used by the poller.
// This is only used for testing.
export function is_poll_descriptor(fd: uintptr) -> boolean {
    return false
}

// FD.raw_control invokes the user-defined function f for a non-IO
// operation.
export function (fd: &FD).raw_control(f: (uintptr) -> unit) -> Error {
    return errors::new("not implemented")
}

// FD.raw_read invokes the user-defined function f for a read operation.
export function (fd: &FD).raw_read(f: (uintptr) -> boolean) -> Error {
    return errors::new("not implemented")
}

// FD.raw_write invokes the user-defined function f for a write operation.
export function (fd: &FD).raw_write(f: (uintptr) -> boolean) -> Error {
    return errors::new("not implemented")
}

//go:linkname dup_close_on_exec internal/poll.DupCloseOnExec
export function dup_close_on_exec(fd: integer) -> (integer, string, Error) {
    let (nfd, err) = syscall::dup(fd as integer, -1)
    if err != nil {
        return (0, "dup", err)
    }
    return (nfd, "", nil)
}
