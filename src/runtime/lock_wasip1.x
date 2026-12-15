// Copyright 2023 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
//x:build wasip1

// X 0.0.1 — src/runtime/lock_wasip1.x
module runtime

import unsafe as _

const MUTEX_UNLOCKED = 0

const MUTEX_LOCKED = 1

const ACTIVE_SPIN = 4

const ACTIVE_SPIN_CNT = 30

const MUTEX_M_LOCKS_DELTA = 16

struct MWaitList {}

//x:linkname lock_verify_m_size runtime.lockVerifyMSize
function lock_verify_m_size() {
}

//x:linkname mutex_contended_inner runtime.mutexContended
function mutex_contended_inner(l: &Mutex_inner) -> boolean {
    return false
}

//x:linkname lock_inner runtime.lock
function lock_inner(l: &Mutex_inner) {
    lock_with_rank(l, get_lock_rank(l))
}

function lock2(mutable l: &Mutex_inner) {
    if l.key == MUTEX_LOCKED {
        throw("self deadlock")
    }
    let mutable gp = getg_inner()
    if gp.m.locks < 0 {
        throw("lock count")
    }
    gp.m.locks += MUTEX_M_LOCKS_DELTA
    l.key = MUTEX_LOCKED
}

//x:linkname unlock_inner runtime.unlock
function unlock_inner(l: &Mutex_inner) {
    unlock_with_rank(l)
}

function unlock2(mutable l: &Mutex_inner) {
    if l.key == MUTEX_UNLOCKED {
        throw("unlock of unlocked lock")
    }
    let mutable gp = getg_inner()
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
    let gp = getg_inner()
    if gp == gp.m.g0 {
        throw("notetsleepg on g0")
    }
    let deadline = nanotime_inner() + ns
    loop {
        if n.key != 0 {
            return true
        }
        if sched_yield() != 0 {
            throw("sched_yield failed")
        }
        gosched()
        if ns >= 0 and nanotime_inner() >= deadline {
            return false
        }
    }
}

//x:linkname before_idle runtime.beforeIdle
function before_idle(_: int64, _: int64) -> (&G_inner, boolean) {
    return (nil, false)
}

//x:linkname check_timeouts runtime.checkTimeouts
function check_timeouts() {
}

//x:wasmimport wasi_snapshot_preview1 sched_yield
extern function sched_yield() -> Errno
