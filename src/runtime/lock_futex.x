// Copyright 2011 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
//x:build dragonfly || freebsd || linux

// X 0.0.2 — src/runtime/lock_futex.x
module runtime

import internal.runtime.atomic
import unsafe

// We use the uintptr mutex.key and note.key as a uint32.
//x:nosplit
function key32(p: &uintptr) -> &uint32 {
    return p as unsafe::Pointer as &uint32
}

// One-time notifications.
function noteclear(mutable n: &Note) {
    n.key = 0
}

function notewakeup(mutable n: &Note) {
    let old = atomic::xchg(key32(&n.key), 1)
    if old != 0 {
        print("notewakeup - double wakeup (", old, ")\n")
        throw("notewakeup - double wakeup")
    }
    futexwakeup(key32(&n.key), 1)
}

function notesleep(mutable n: &Note) {
    let mutable gp = getg_inner()
    if gp != gp.m.g0 {
        throw("notesleep not on g0")
    }
    let mutable ns = (-1) as int64
    if *cgo_yield_inner != nil {
        ns = 10e6
    }
    while atomic::load(key32(&n.key)) == 0 {
        gp.m.blocked = true
        futexsleep(key32(&n.key), 0, ns)
        if *cgo_yield_inner != nil {
            asmcgocall(*cgo_yield_inner, nil)
        }
        gp.m.blocked = false
    }
}

// May run with m.p==nil if called from notetsleep, so write barriers
// are not allowed.
//x:nosplit
//x:nowritebarrier
function notetsleep_internal(mutable n: &Note, mutable ns: int64) -> boolean {
    let mutable gp = getg_inner()
    if ns < 0 {
        if *cgo_yield_inner != nil {
            ns = 10e6
        }
        while atomic::load(key32(&n.key)) == 0 {
            gp.m.blocked = true
            futexsleep(key32(&n.key), 0, ns)
            if *cgo_yield_inner != nil {
                asmcgocall(*cgo_yield_inner, nil)
            }
            gp.m.blocked = false
        }
        return true
    }
    if atomic::load(key32(&n.key)) != 0 {
        return true
    }
    let deadline = nanotime_inner() + ns
    loop {
        if *cgo_yield_inner != nil and ns > 10e6 {
            ns = 10e6
        }
        gp.m.blocked = true
        futexsleep(key32(&n.key), 0, ns)
        if *cgo_yield_inner != nil {
            asmcgocall(*cgo_yield_inner, nil)
        }
        gp.m.blocked = false
        if atomic::load(key32(&n.key)) != 0 {
            break
        }
        let now = nanotime_inner()
        if now >= deadline {
            break
        }
        ns = deadline - now
    }
    return atomic::load(key32(&n.key)) != 0
}

function notetsleep(n: &Note, ns: int64) -> boolean {
    let gp = getg_inner()
    if gp != gp.m.g0 and gp.m.preemptoff != "" {
        throw("notetsleep not on g0")
    }
    return notetsleep_internal(n, ns)
}

// same as runtime·notetsleep, but called on user g (not g0)
// calls only nosplit functions between entersyscallblock/exitsyscall.
function notetsleepg(n: &Note, ns: int64) -> boolean {
    let gp = getg_inner()
    if gp == gp.m.g0 {
        throw("notetsleepg on g0")
    }
    entersyscallblock()
    let ok = notetsleep_internal(n, ns)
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

//x:nosplit
function semacreate(mp: &M_inner) {
}

//x:nosplit
function semasleep(ns: int64) -> int32 {
    let mutable mp = getg_inner().m
    {
        let mutable v = atomic::xadd(&mp.m_os.waitsema, -1)
        loop {
            if v as int32 >= 0 {
                return 0
            }
            futexsleep(&mp.m_os.waitsema, v, ns)
            if ns >= 0 {
                if v as int32 >= 0 {
                    return 0
                } else {
                    return -1
                }
            }
            v = atomic::load(&mp.m_os.waitsema)
        }
    }
}

//x:nosplit
function semawakeup(mutable mp: &M_inner) {
    let v = atomic::xadd(&mp.m_os.waitsema, 1)
    if v == 0 {
        futexwakeup(&mp.m_os.waitsema, 1)
    }
}
