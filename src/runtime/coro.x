// Copyright 2023 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.1 — src/runtime/coro.x
module runtime

import internal.runtime.sys
import unsafe

// A coro represents extra concurrency without extra parallelism,
// as would be needed for a coroutine implementation.
// The coro does not represent a specific coroutine, only the ability
// to do coroutine-style control transfers.
// It can be thought of as like a special channel that always has
// a task blocked on it. If another task calls coroswitch(c),
// the caller becomes the task blocked in c, and the task
// formerly blocked in c starts running.
// These switches continue until a call to coroexit(c),
// which ends the use of the coro by releasing the blocked
// task in c and exiting the current task.
// Coros are heap allocated and garbage collected, so that user code
// can hold a pointer to a coro without causing potential dangling
// pointer errors.
struct Coro {
    gp: Guintptr,
    f: (&Coro) -> unit,
    mp: &M_inner,
    locked_ext: uint32,
    locked_int: uint32,
}

// newcoro creates a new coro containing a
// task blocked waiting to run f
// and returns that coro.
function newcoro(f: (&Coro) -> unit) -> &Coro {
    let mutable c = &Coro {}
    c.f = f
    let pc = sys::get_caller_pc()
    let mutable gp = getg_inner()
    systemstack(function() {
        let mp = gp.m
        let mutable start = corostart
        let startfv = *((&start) as unsafe::Pointer as &&Funcval)
        gp = newproc1(startfv, gp, pc, true, WAIT_REASON_COROUTINE)
        if mp.locked_ext + mp.locked_int != 0 {
            c.mp = mp
            c.locked_ext = mp.locked_ext
            c.locked_int = mp.locked_int
        }
    })
    gp.coroarg = c
    c.gp.set(gp)
    return c
}

// corostart is the entry func for a new coroutine.
// It runs the coroutine user function f passed to corostart
// and then calls coroexit to remove the extra concurrency.
function corostart() {
    let mutable gp = getg_inner()
    let c = gp.coroarg
    gp.coroarg = nil
    defer coroexit(c)
    c.f(c)
}

// coroexit is like coroswitch but closes the coro
// and exits the current task
function coroexit(c: &Coro) {
    let mutable gp = getg_inner()
    gp.coroarg = c
    gp.coroexit = true
    mcall(coroswitch_m)
}

// coroswitch switches to the task blocked on c
// and then blocks the current task on c.
function coroswitch(c: &Coro) {
    let mutable gp = getg_inner()
    gp.coroarg = c
    mcall(coroswitch_m)
}

// coroswitch_m is the implementation of coroswitch
// that runs on the m stack.
// Note: Coroutine switches are expected to happen at
// an order of magnitude (or more) higher frequency
// than regular task switches, so this path is heavily
// optimized to remove unnecessary work.
// The fast path here is three CAS: the one at the top on gp.atomicstatus,
// the one in the middle to choose the next g,
// and the one at the bottom on gnext.atomicstatus.
// It is important not to add more atomic operations or other
// expensive operations to the fast path.
function coroswitch_m(mutable gp: &G_inner) {
    let mutable c = gp.coroarg
    gp.coroarg = nil
    let exit = gp.coroexit
    gp.coroexit = false
    let mutable mp = gp.m
    let locked = gp.lockedm != 0
    if c.mp != nil or locked {
        if mp != c.mp or mp.locked_int != c.locked_int or mp.locked_ext != c.locked_ext {
            print("coro: got thread ", mp as unsafe::Pointer, ", want ", c.mp as unsafe::Pointer, "\n")
            print("coro: got lock internal ", mp.locked_int, ", want ", c.locked_int, "\n")
            print("coro: got lock external ", mp.locked_ext, ", want ", c.locked_ext, "\n")
            throw("coro: OS thread locking must match locking at coroutine creation")
        }
    }
    let trace = trace_acquire()
    let mutable can_cas = true
    let mutable bubble = gp.bubble
    if bubble != nil {
        can_cas = false
        bubble.inc_active()
    }
    if locked {
        gp.lockedm.set(nil)
    }
    if exit {
        gdestroy(gp)
        gp = nil
    } else {
        gp.waitreason = WAIT_REASON_COROUTINE
        if not can_cas or not gp.atomicstatus.compare_and_swap(GRUNNING, GWAITING) {
            casgstatus(gp, GRUNNING, GWAITING)
        }
        set_m_no_wb(&gp.m, nil)
    }
    let mutable gnext: &G_inner = nil
    loop {
        let next = c.gp
        if next.ptr() == nil {
            throw("coroswitch on exited coro")
        }
        let mutable self: Guintptr = 0
        self.set(gp)
        if c.gp.cas(next, self) {
            gnext = next.ptr()
            break
        }
    }
    if gnext == gp {
        throw("coroswitch of a goroutine to itself")
    }
    if trace.ok() {
        trace.go_switch(gnext, exit)
    }
    set_g_no_wb(&mp.curg, gnext)
    set_m_no_wb(&gnext.m, mp)
    if goroutine_profile_inner.active {
        try_record_goroutine_profile(gnext, nil, osyield)
    }
    if not can_cas or not gnext.atomicstatus.compare_and_swap(GWAITING, GRUNNING) {
        casgstatus(gnext, GWAITING, GRUNNABLE)
        casgstatus(gnext, GRUNNABLE, GRUNNING)
    }
    if locked {
        mp.lockedg.set(gnext)
        gnext.lockedm.set(mp)
    }
    if trace.ok() {
        trace_release(trace)
    }
    if bubble != nil {
        bubble.dec_active()
    }
    gogo(&gnext.sched)
}

//x:linknamestd newcoro runtime.newcoro
//x:linknamestd coroswitch runtime.coroswitch
