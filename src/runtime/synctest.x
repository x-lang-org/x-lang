// Copyright 2024 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.2 — src/runtime/synctest.x
module runtime

import internal.runtime.atomic
import internal.runtime.sys
import unsafe

// A synctestBubble is a set of tasks started by synctest.Run.
struct SynctestBubble {
    mu: Mutex_inner,
    timers: Timers,
    id: uint64,
    now: int64,
    root: &G_inner,
    waiter: &G_inner,
    main: &G_inner,
    waiting: boolean,
    done: boolean,
    total: integer,
    running: integer,
    active: integer,
}

// SynctestBubble.changegstatus is called when the non-lock status of a g changes.
// It is never called with a Gscanstatus.
function (mutable bubble: &SynctestBubble).changegstatus(gp: &G_inner, oldval: uint32, newval: uint32) {
    let mutable total_delta = 0
    let mutable was_running = true
    when oldval is {
        GDEAD | GDEADEXTRA => {
            was_running = false
            total_delta += 1
        }
        GWAITING => {
            if gp.waitreason.is_idle_in_synctest() {
                was_running = false
            }
        }
    }
    let mutable is_running = true
    when newval is {
        GDEAD | GDEADEXTRA => {
            is_running = false
            total_delta -= 1
            if gp == bubble.main {
                bubble.done = true
            }
        }
        GWAITING => {
            if gp.waitreason.is_idle_in_synctest() {
                is_running = false
            }
        }
    }
    if was_running == is_running and total_delta == 0 {
        return
    }
    lock_inner(&bubble.mu)
    bubble.total += total_delta
    if was_running != is_running {
        if is_running {
            bubble.running += 1
        } else {
            bubble.running -= 1
            if RACEENABLED_inner and newval != GDEAD and newval != GDEADEXTRA {
                racereleasemergeg(gp, bubble.raceaddr())
            }
        }
    }
    if bubble.total < 0 {
        fatal("total < 0")
    }
    if bubble.running < 0 {
        fatal("running < 0")
    }
    let wake = bubble.maybe_wake_locked()
    unlock_inner(&bubble.mu)
    if wake != nil {
        goready(wake, 0)
    }
}

// SynctestBubble.inc_active increments the active-count for the bubble.
// A bubble does not become durably blocked while the active-count is non-zero.
function (mutable bubble: &SynctestBubble).inc_active() {
    lock_inner(&bubble.mu)
    bubble.active += 1
    unlock_inner(&bubble.mu)
}

// SynctestBubble.dec_active decrements the active-count for the bubble.
function (mutable bubble: &SynctestBubble).dec_active() {
    lock_inner(&bubble.mu)
    bubble.active -= 1
    if bubble.active < 0 {
        throw("active < 0")
    }
    let wake = bubble.maybe_wake_locked()
    unlock_inner(&bubble.mu)
    if wake != nil {
        goready(wake, 0)
    }
}

// SynctestBubble.maybe_wake_locked returns a g to wake if the bubble is durably blocked.
function (mutable bubble: &SynctestBubble).maybe_wake_locked() -> &G_inner {
    if bubble.running > 0 or bubble.active > 0 {
        return nil
    }
    bubble.active += 1
    let next = bubble.timers.wake_time()
    if next > 0 and next <= bubble.now {
        return bubble.root
    }
    {
        let gp = bubble.waiter
        if gp != nil {
            return gp
        }
    }
    return bubble.root
}

function (bubble: &SynctestBubble).raceaddr() -> unsafe::Pointer {
    return bubble as unsafe::Pointer
}

//x:linkname bubble_gen runtime.bubbleGen
let mutable bubble_gen: atomic::Uint64

//x:linkname synctest_run internal/synctest.Run
function synctest_run(mutable f: () -> unit) {
    let mutable gp = getg_inner()
    if gp.bubble != nil {
        panic("synctest.Run called from within a synctest bubble")
    }
    let mutable bubble = &SynctestBubble { id: bubble_gen.add(1), total: 1, running: 1, root: gp }
    const SYNCTEST_BASE_TIME = 946684800000000000
    bubble.now = SYNCTEST_BASE_TIME
    lock_init(&bubble.mu, LOCK_RANK_SYNCTEST)
    lock_init(&bubble.timers.mu, LOCK_RANK_TIMERS)
    gp.bubble = bubble
    defer function() {
        gp.bubble = nil
    }()
    let pc = sys::get_caller_pc()
    systemstack(function() {
        let fv = *((&f) as unsafe::Pointer as &&Funcval)
        bubble.main = newproc1(fv, gp, pc, false, WAIT_REASON_ZERO)
        let pp = getg_inner().m.p.ptr()
        runqput(pp, bubble.main, true)
        wakep()
    })
    lock_inner(&bubble.mu)
    bubble.active += 1
    loop {
        unlock_inner(&bubble.mu)
        systemstack(function() {
            let curg = gp.m.curg
            gp.m.curg = nil
            gp.bubble.timers.check(bubble.now, bubble)
            gp.m.curg = curg
        })
        gopark(synctestidle_c, nil, WAIT_REASON_SYNCTEST_RUN, TRACE_BLOCK_SYNCTEST, 0)
        lock_inner(&bubble.mu)
        if bubble.active < 0 {
            throw("active < 0")
        }
        let next = bubble.timers.wake_time()
        if next == 0 {
            break
        }
        if next < bubble.now {
            throw("time went backwards")
        }
        if bubble.done {
            break
        }
        bubble.now = next
    }
    let total = bubble.total
    unlock_inner(&bubble.mu)
    if RACEENABLED_inner {
        raceacquireg(gp, gp.bubble.raceaddr())
    }
    if total != 1 {
        let mutable reason: string = ""
        if bubble.done {
            reason = "deadlock: main bubble goroutine has exited but blocked goroutines remain"
        } else {
            reason = "deadlock: all goroutines in bubble are blocked"
        }
        panic(SynctestDeadlockError { reason: reason, bubble: bubble })
    }
    if gp.timer != nil and gp.timer.is_fake {
        throw("synctest root goroutine has a fake timer")
    }
}

struct SynctestDeadlockError {
    reason: string,
    bubble: &SynctestBubble,
}

export function (e: SynctestDeadlockError).error() -> string {
    return e.reason
}

function synctestidle_c(mutable gp: &G_inner, _: unsafe::Pointer) -> boolean {
    lock_inner(&gp.bubble.mu)
    let mutable can_idle = true
    if gp.bubble.running == 0 and gp.bubble.active == 1 {
        can_idle = false
    } else {
        gp.bubble.active -= 1
    }
    unlock_inner(&gp.bubble.mu)
    return can_idle
}

//x:linkname synctest_wait internal/synctest.Wait
function synctest_wait() {
    let mutable gp = getg_inner()
    if gp.bubble == nil {
        panic("goroutine is not in a bubble")
    }
    lock_inner(&gp.bubble.mu)
    if gp.bubble.waiting {
        unlock_inner(&gp.bubble.mu)
        panic("wait already in progress")
    }
    gp.bubble.waiting = true
    unlock_inner(&gp.bubble.mu)
    gopark(synctestwait_c, nil, WAIT_REASON_SYNCTEST_WAIT, TRACE_BLOCK_SYNCTEST, 0)
    lock_inner(&gp.bubble.mu)
    gp.bubble.active -= 1
    if gp.bubble.active < 0 {
        throw("active < 0")
    }
    gp.bubble.waiter = nil
    gp.bubble.waiting = false
    unlock_inner(&gp.bubble.mu)
    if RACEENABLED_inner {
        raceacquireg(gp, gp.bubble.raceaddr())
    }
}

function synctestwait_c(mutable gp: &G_inner, _: unsafe::Pointer) -> boolean {
    lock_inner(&gp.bubble.mu)
    if gp.bubble.running == 0 and gp.bubble.active == 0 {
        throw("running == 0 && active == 0")
    }
    gp.bubble.waiter = gp
    unlock_inner(&gp.bubble.mu)
    return true
}

//x:linkname synctest_is_in_bubble internal/synctest.IsInBubble
function synctest_is_in_bubble() -> boolean {
    return getg_inner().bubble != nil
}

//x:linkname synctest_acquire internal/synctest.acquire
function synctest_acquire() -> any {
    {
        let mutable bubble = getg_inner().bubble
        if bubble != nil {
            bubble.inc_active()
            return bubble
        }
    }
    return nil
}

//x:linkname synctest_release internal/synctest.release
function synctest_release(bubble: any) {
    (assert_as<&SynctestBubble>(bubble)).dec_active()
}

//x:linkname synctest_in_bubble internal/synctest.inBubble
function synctest_in_bubble(bubble: any, f: () -> unit) {
    let mutable gp = getg_inner()
    if gp.bubble != nil {
        panic("goroutine is already bubbled")
    }
    gp.bubble = assert_as<&SynctestBubble>(bubble)
    defer function() {
        gp.bubble = nil
    }()
    f()
}

// SpecialBubble is a special used to associate objects with bubbles.
struct SpecialBubble {
    _: sys::NotInHeap,
    special: Special,
    bubbleid: uint64,
}

const BUBBLE_ASSOC_UNBUBBLED_inner = 0

const BUBBLE_ASSOC_CURRENT_BUBBLE_inner = 1

const BUBBLE_ASSOC_OTHER_BUBBLE_inner = 2

//x:linkname get_or_set_bubble_special runtime.getOrSetBubbleSpecial
// get_or_set_bubble_special checks the special record for p's bubble membership.
// If add is true and p is not associated with any bubble,
// it adds a special record for p associating it with bubbleid.
// It returns ok==true if p is associated with bubbleid
// (including if a new association was added),
// and ok==false if not.
function get_or_set_bubble_special(p: unsafe::Pointer, bubbleid: uint64, add: boolean) -> integer {
    let mutable assoc: integer = 0
    let mutable span = span_of_heap(p as uintptr)
    if span == nil {
        return BUBBLE_ASSOC_UNBUBBLED_inner
    }
    let mp = acquirem_inner()
    span.ensure_swept()
    let offset = (p as uintptr) - span.base()
    lock_inner(&span.speciallock)
    let (mutable iter, exists) = span.special_find_splice_point(offset, KIND_SPECIAL_BUBBLE)
    if exists {
        let s = (*iter) as unsafe::Pointer as &SpecialBubble
        if s.bubbleid == bubbleid {
            assoc = BUBBLE_ASSOC_CURRENT_BUBBLE_inner
        } else {
            assoc = BUBBLE_ASSOC_OTHER_BUBBLE_inner
        }
    } else if add {
        lock_inner(&mheap_.speciallock)
        let mutable s = mheap_.special_bubble_alloc.alloc() as &SpecialBubble
        unlock_inner(&mheap_.speciallock)
        s.bubbleid = bubbleid
        s.special.kind = KIND_SPECIAL_BUBBLE
        s.special.offset = offset
        s.special.next = *iter
        *iter = s as unsafe::Pointer as &Special
        span_has_specials(span)
        assoc = BUBBLE_ASSOC_CURRENT_BUBBLE_inner
    } else {
        assoc = BUBBLE_ASSOC_UNBUBBLED_inner
    }
    unlock_inner(&span.speciallock)
    releasem_inner(mp)
    return assoc
}

// synctest_associate associates p with the current bubble.
// It returns false if p is already associated with a different bubble.
//x:linkname synctest_associate internal/synctest.associate
function synctest_associate(p: unsafe::Pointer) -> integer {
    return get_or_set_bubble_special(p, getg_inner().bubble.id, true)
}

// synctest_disassociate disassociates p from its bubble.
//x:linkname synctest_disassociate internal/synctest.disassociate
function synctest_disassociate(p: unsafe::Pointer) {
    removespecial(p, KIND_SPECIAL_BUBBLE)
}

// synctest_is_associated reports whether p is associated with the current bubble.
//x:linkname synctest_is_associated internal/synctest.isAssociated
function synctest_is_associated(p: unsafe::Pointer) -> boolean {
    return get_or_set_bubble_special(p, getg_inner().bubble.id, false) == BUBBLE_ASSOC_CURRENT_BUBBLE_inner
}
