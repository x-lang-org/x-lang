// Copyright 2013 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/internal/poll/fd_mutex.go
module poll

import sync.atomic
import unsafe as _

// FdMutex is a specialized synchronization primitive that manages
// lifetime of an fd and serializes access to Read, Write and Close
// methods on FD.
struct FdMutex {
    state: uint64,
    rsema: uint32,
    wsema: uint32,
}

const MUTEX_CLOSED = 1 << 0

const MUTEX_R_LOCK = 1 << 1

const MUTEX_W_LOCK = 1 << 2

const MUTEX_REF = 1 << 3

const MUTEX_REF_MASK = ((1 << 20) - 1) << 3

const MUTEX_R_WAIT = 1 << 23

const MUTEX_R_MASK = ((1 << 20) - 1) << 23

const MUTEX_W_WAIT = 1 << 43

const MUTEX_W_MASK = ((1 << 20) - 1) << 43

const READLOCK = true

const WRITE_LOCK = false

const WAIT_LOCK = true

const TRY_LOCK = false

const OVERFLOW_MSG = "too many concurrent operations on a single file or socket (max 1048575)"

// FdMutex.incref adds a reference to mu.
// It reports whether mu is available for reading or writing.
function (mutable mu: &FdMutex).incref() -> boolean {
    loop {
        let old = atomic::load_uint64(&mu.state)
        if old & MUTEX_CLOSED != 0 {
            return false
        }
        let new = old + MUTEX_REF
        if new & MUTEX_REF_MASK == 0 {
            panic(OVERFLOW_MSG)
        }
        if atomic::compare_and_swap_uint64(&mu.state, old, new) {
            return true
        }
    }
}

// FdMutex.incref_and_close sets the state of mu to closed.
// It returns false if the file was already closed.
function (mutable mu: &FdMutex).incref_and_close() -> boolean {
    loop {
        let mutable old = atomic::load_uint64(&mu.state)
        if old & MUTEX_CLOSED != 0 {
            return false
        }
        let mutable new = (old | MUTEX_CLOSED) + MUTEX_REF
        if new & MUTEX_REF_MASK == 0 {
            panic(OVERFLOW_MSG)
        }
        new &= ~((MUTEX_R_MASK | MUTEX_W_MASK) as uint64)
        if atomic::compare_and_swap_uint64(&mu.state, old, new) {
            while old & MUTEX_R_MASK != 0 {
                old -= MUTEX_R_WAIT
                runtime_semrelease(&mu.rsema)
            }
            while old & MUTEX_W_MASK != 0 {
                old -= MUTEX_W_WAIT
                runtime_semrelease(&mu.wsema)
            }
            return true
        }
    }
}

// FdMutex.decref removes a reference from mu.
// It reports whether there is no remaining reference.
function (mutable mu: &FdMutex).decref() -> boolean {
    loop {
        let old = atomic::load_uint64(&mu.state)
        if old & MUTEX_REF_MASK == 0 {
            panic("inconsistent poll.fdMutex")
        }
        let new = old - MUTEX_REF
        if atomic::compare_and_swap_uint64(&mu.state, old, new) {
            return new & (MUTEX_CLOSED | MUTEX_REF_MASK) == MUTEX_CLOSED
        }
    }
}

// lock adds a reference to mu and locks mu.
// It reports whether mu is available for reading or writing.
// If wait is false, lock fails immediately if mu is not available.
function (mutable mu: &FdMutex).rwlock(read: boolean, wait: boolean) -> boolean {
    let mutable mutex_bit: uint64 = 0
    let mutable mutex_wait: uint64 = 0
    let mutable mutex_mask: uint64 = 0
    let mutable mutex_sema: &uint32 = nil
    if read {
        mutex_bit = MUTEX_R_LOCK
        mutex_wait = MUTEX_R_WAIT
        mutex_mask = MUTEX_R_MASK
        mutex_sema = &mu.rsema
    } else {
        mutex_bit = MUTEX_W_LOCK
        mutex_wait = MUTEX_W_WAIT
        mutex_mask = MUTEX_W_MASK
        mutex_sema = &mu.wsema
    }
    loop {
        let old = atomic::load_uint64(&mu.state)
        if old & MUTEX_CLOSED != 0 {
            return false
        }
        let mutable new: uint64 = 0
        if old & mutex_bit == 0 {
            new = (old | mutex_bit) + MUTEX_REF
            if new & MUTEX_REF_MASK == 0 {
                panic(OVERFLOW_MSG)
            }
        } else {
            if not wait {
                return false
            }
            new = old + mutex_wait
            if new & mutex_mask == 0 {
                panic(OVERFLOW_MSG)
            }
        }
        if atomic::compare_and_swap_uint64(&mu.state, old, new) {
            if old & mutex_bit == 0 {
                return true
            }
            runtime_semacquire(mutex_sema)
        }
    }
}

// unlock removes a reference from mu and unlocks mu.
// It reports whether there is no remaining reference.
function (mutable mu: &FdMutex).rwunlock(read: boolean) -> boolean {
    let mutable mutex_bit: uint64 = 0
    let mutable mutex_wait: uint64 = 0
    let mutable mutex_mask: uint64 = 0
    let mutable mutex_sema: &uint32 = nil
    if read {
        mutex_bit = MUTEX_R_LOCK
        mutex_wait = MUTEX_R_WAIT
        mutex_mask = MUTEX_R_MASK
        mutex_sema = &mu.rsema
    } else {
        mutex_bit = MUTEX_W_LOCK
        mutex_wait = MUTEX_W_WAIT
        mutex_mask = MUTEX_W_MASK
        mutex_sema = &mu.wsema
    }
    loop {
        let old = atomic::load_uint64(&mu.state)
        if old & mutex_bit == 0 or old & MUTEX_REF_MASK == 0 {
            panic("inconsistent poll.fdMutex")
        }
        let mutable new = (old & ~mutex_bit) - MUTEX_REF
        if old & mutex_mask != 0 {
            new -= mutex_wait
        }
        if atomic::compare_and_swap_uint64(&mu.state, old, new) {
            if old & mutex_mask != 0 {
                runtime_semrelease(mutex_sema)
            }
            return new & (MUTEX_CLOSED | MUTEX_REF_MASK) == MUTEX_CLOSED
        }
    }
}

//go:linkname runtime_semacquire internal/poll.runtime_Semacquire
// Implemented in runtime package.
extern function runtime_semacquire(sema: &uint32)

//go:linkname runtime_semrelease internal/poll.runtime_Semrelease
extern function runtime_semrelease(sema: &uint32)

// FD.incref adds a reference to fd.
// It returns an error when fd cannot be used.
function (mutable fd: &FD).incref() -> Error {
    if not fd.fdmu.incref() {
        return err_closing(fd.is_file)
    }
    return nil
}

// FD.decref removes a reference from fd.
// It also closes fd when the state of fd is set to closed and there
// is no remaining reference.
function (mutable fd: &FD).decref() -> Error {
    if fd.fdmu.decref() {
        return fd.destroy()
    }
    return nil
}

// FD.read_lock adds a reference to fd and locks fd for reading.
// It returns an error when fd cannot be used for reading.
function (mutable fd: &FD).read_lock() -> Error {
    if not fd.fdmu.rwlock(READLOCK, WAIT_LOCK) {
        return err_closing(fd.is_file)
    }
    return nil
}

// FD.read_unlock removes a reference from fd and unlocks fd for reading.
// It also closes fd when the state of fd is set to closed and there
// is no remaining reference.
function (mutable fd: &FD).read_unlock() {
    if fd.fdmu.rwunlock(READLOCK) {
        fd.destroy()
    }
}

// FD.write_lock adds a reference to fd and locks fd for writing.
// It returns an error when fd cannot be used for writing.
function (mutable fd: &FD).write_lock() -> Error {
    if not fd.fdmu.rwlock(WRITE_LOCK, WAIT_LOCK) {
        return err_closing(fd.is_file)
    }
    return nil
}

// FD.write_unlock removes a reference from fd and unlocks fd for writing.
// It also closes fd when the state of fd is set to closed and there
// is no remaining reference.
function (mutable fd: &FD).write_unlock() {
    if fd.fdmu.rwunlock(WRITE_LOCK) {
        fd.destroy()
    }
}

// FD.read_write_lock adds a reference to fd and locks fd for reading and writing.
// It returns an error when fd cannot be used for reading and writing.
function (mutable fd: &FD).read_write_lock() -> Error {
    if not fd.fdmu.rwlock(READLOCK, WAIT_LOCK) {
        return err_closing(fd.is_file)
    }
    if not fd.fdmu.rwlock(WRITE_LOCK, WAIT_LOCK) {
        if fd.fdmu.rwunlock(READLOCK) {
            fd.destroy()
        }
        return err_closing(fd.is_file)
    }
    return nil
}

// FD.try_read_write_lock tries to add a reference to fd and lock fd for reading and writing.
// It returns (false, nil) when fd is not available for reading and writing but is not closing.
// It returns (false, errClosing) when fd is closing.
function (mutable fd: &FD).try_read_write_lock() -> (boolean, Error) {
    if not fd.fdmu.rwlock(READLOCK, TRY_LOCK) {
        if fd.closing() {
            return (false, err_closing(fd.is_file))
        }
        return (false, nil)
    }
    if not fd.fdmu.rwlock(WRITE_LOCK, TRY_LOCK) {
        if fd.fdmu.rwunlock(READLOCK) {
            fd.destroy()
        }
        if fd.closing() {
            return (false, err_closing(fd.is_file))
        }
        return (false, nil)
    }
    return (true, nil)
}

// FD.read_write_unlock removes a reference from fd and unlocks fd for reading and writing.
// It also closes fd when the state of fd is set to closed and there
// is no remaining reference.
function (mutable fd: &FD).read_write_unlock() {
    fd.fdmu.rwunlock(READLOCK)
    if fd.fdmu.rwunlock(WRITE_LOCK) {
        fd.destroy()
    }
}

// FD.closing returns true if fd is closing.
function (mutable fd: &FD).closing() -> boolean {
    return atomic::load_uint64(&fd.fdmu.state) & MUTEX_CLOSED != 0
}
