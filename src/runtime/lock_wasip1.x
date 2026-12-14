// Copyright 2023 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
//go:build wasip1

// Translated from go1.27.5 src/runtime/lock_wasip1.go
module runtime

import unsafe as _

const MUTEX_UNLOCKED = 0

const MUTEX_LOCKED = 1

const ACTIVE_SPIN = 4

const ACTIVE_SPIN_CNT = 30

const MUTEX_M_LOCKS_DELTA = 16

struct MWaitList {}

//go:linkname lock_verify_m_size runtime.lockVerifyMSize
function lock_verify_m_size() {
}

//go:linkname mutex_contended runtime.mutexContended
function mutex_contended(l: &Mutex) -> boolean {
    return false
}

function lock(l: &Mutex) {
    lock_with_rank(l, get_lock_rank(l))
}

function lock2(mutable l: &Mutex) {
    if l.key == MUTEX_LOCKED {
        throw("self deadlock")
    }
    let mutable gp = getg()
    if gp.m.locks < 0 {
        throw("lock count")
    }
    gp.m.locks += MUTEX_M_LOCKS_DELTA
    l.key = MUTEX_LOCKED
}

function unlock(l: &Mutex) {
    unlock_with_rank(l)
}

function unlock2(mutable l: &Mutex) {
    if l.key == MUTEX_UNLOCKED {
        throw("unlock of unlocked lock")
    }
    let mutable gp = getg()
    gp.m.locks -= MUTEX_M_LOCKS_DELTA
    if gp.m.locks < 0 {
        throw("lock count")
    }
    l.key = MUTEX_UNLOCKED
}

// One-time notifications.
function noteclear(mutable n: &Note) {
    n.key = 0
}

function notewakeup(mutable n: &Note) {
    if n.key != 0 {
        print("notewakeup - double wakeup (", n.key, ")\n")
        throw("notewakeup - double wakeup")
    }
    n.key = 1
}

function notesleep(n: &Note) {
    throw("notesleep not supported by wasi")
}

function notetsleep(n: &Note, ns: int64) -> boolean {
    throw("notetsleep not supported by wasi")
    return false
}

// same as runtime·notetsleep, but called on user g (not g0)
function notetsleepg(n: &Note, ns: int64) -> boolean {
    let gp = getg()
    if gp == gp.m.g0 {
        throw("notetsleepg on g0")
    }
    let deadline = nanotime() + ns
    loop {
        if n.key != 0 {
            return true
        }
        if sched_yield() != 0 {
            throw("sched_yield failed")
        }
        gosched()
        if ns >= 0 and nanotime() >= deadline {
            return false
        }
    }
}

//go:linkname before_idle runtime.beforeIdle
function before_idle(_: int64, _: int64) -> (&G, boolean) {
    return (nil, false)
}

//go:linkname check_timeouts runtime.checkTimeouts
function check_timeouts() {
}

//go:wasmimport wasi_snapshot_preview1 sched_yield
extern function sched_yield() -> Errno
