// Copyright 2011 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
//x:build aix || darwin || netbsd || openbsd || plan9 || solaris || windows

// X 0.0.1 — src/runtime/lock_sema.x
module runtime

import internal.runtime.atomic
import unsafe

const LOCKED: uintptr = 1

// One-time notifications.
function noteclear(mutable n: &Note) {
    n.key = 0
}

function notewakeup(mutable n: &Note) {
    let mutable v: uintptr = 0
    loop {
        v = atomic::loaduintptr(&n.key)
        if atomic::casuintptr(&n.key, v, LOCKED) {
            break
        }
    }
    when {
        v == 0 => {
        }
        v == LOCKED => {
            throw("notewakeup - double wakeup")
        }
        _ => {
            semawakeup(v as unsafe::Pointer as &M_inner)
        }
    }
}

function notesleep(mutable n: &Note) {
    let mutable gp = getg_inner()
    if gp != gp.m.g0 {
        throw("notesleep not on g0")
    }
    semacreate(gp.m)
    if not atomic::casuintptr(&n.key, 0, gp.m as unsafe::Pointer as uintptr) {
        if n.key != LOCKED {
            throw("notesleep - waitm out of sync")
        }
        return
    }
    gp.m.blocked = true
    if *cgo_yield_inner == nil {
        semasleep(-1)
    } else {
        // Sleep for an arbitrary-but-moderate interval to poll libc interceptors.
        const NS = 10e6
        while atomic::loaduintptr(&n.key) == 0 {
            semasleep(NS)
            asmcgocall(*cgo_yield_inner, nil)
        }
    }
    gp.m.blocked = false
}

//x:nosplit
function notetsleep_internal(mutable n: &Note, mutable ns: int64, mutable gp: &G_inner, mutable deadline: int64) -> boolean {
    gp = getg_inner()
    if not atomic::casuintptr(&n.key, 0, gp.m as unsafe::Pointer as uintptr) {
        if n.key != LOCKED {
            throw("notetsleep - waitm out of sync")
        }
        return true
    }
    if ns < 0 {
        gp.m.blocked = true
        if *cgo_yield_inner == nil {
            semasleep(-1)
        } else {
            // Sleep in arbitrary-but-moderate intervals to poll libc interceptors.
            const NS = 10e6
            while semasleep(NS) < 0 {
                asmcgocall(*cgo_yield_inner, nil)
            }
        }
        gp.m.blocked = false
        return true
    }
    deadline = nanotime_inner() + ns
    loop {
        gp.m.blocked = true
        if *cgo_yield_inner != nil and ns > 10e6 {
            ns = 10e6
        }
        if semasleep(ns) >= 0 {
            gp.m.blocked = false
            return true
        }
        if *cgo_yield_inner != nil {
            asmcgocall(*cgo_yield_inner, nil)
        }
        gp.m.blocked = false
        ns = deadline - nanotime_inner()
        if ns <= 0 {
            break
        }
    }
    loop {
        let v = atomic::loaduintptr(&n.key)
        when v is {
            ((gp.m as unsafe::Pointer) as uintptr) => {
                if atomic::casuintptr(&n.key, v, 0) {
                    return false
                }
            }
            LOCKED => {
                gp.m.blocked = true
                if semasleep(-1) < 0 {
                    throw("runtime: unable to acquire - semaphore out of sync")
                }
                gp.m.blocked = false
                return true
            }
            _ => {
                throw("runtime: unexpected waitm - semaphore out of sync")
            }
        }
    }
}

function notetsleep(n: &Note, ns: int64) -> boolean {
    let gp = getg_inner()
    if gp != gp.m.g0 {
        throw("notetsleep not on g0")
    }
    semacreate(gp.m)
    return notetsleep_internal(n, ns, nil, 0)
}

// same as runtime·notetsleep, but called on user g (not g0)
// calls only nosplit functions between entersyscallblock/exitsyscall.
function notetsleepg(n: &Note, ns: int64) -> boolean {
    let gp = getg_inner()
    if gp == gp.m.g0 {
        throw("notetsleepg on g0")
    }
    semacreate(gp.m)
    entersyscallblock()
    let ok = notetsleep_internal(n, ns, nil, 0)
    exitsyscall_inner()
    return ok
}

//x:linkname before_idle runtime.beforeIdle
function before_idle(_: int64, _: int64) -> (&G_inner, boolean) {
    return (nil, false)
}

//x:linkname check_timeouts runtime.checkTimeouts
function check_timeouts() {
}
