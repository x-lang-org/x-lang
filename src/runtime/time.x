// Copyright 2009 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// Time-related runtime and pieces of package time.

// X 0.0.3 — src/runtime/time.x
module runtime

import internal.abi
import internal.runtime.atomic
import internal.runtime.sys
import unsafe

//x:linkname time_runtime_now time.runtimeNow
function time_runtime_now() -> (int64, int32, int64) {
    let mutable sec: int64 = 0
    let mutable nsec: int32 = 0
    {
        let bubble = getg_inner().bubble
        if bubble != nil {
            sec = bubble.now / (1000 * 1000 * 1000)
            nsec = (bubble.now % (1000 * 1000 * 1000)) as int32
            return (sec, nsec, 0)
        }
    }
    return time_now()
}

//x:linkname crypto_internal_fips140deps_time_mono_time crypto/internal/fips140deps/time.monoTime
function crypto_internal_fips140deps_time_mono_time() -> int64 {
    let mutable mono: int64 = 0
    (_, _, mono) = time_now()
    return mono
}

//x:linkname time_runtime_nano time.runtimeNano
function time_runtime_nano() -> int64 {
    let gp = getg_inner()
    if gp.bubble != nil {
        return gp.bubble.now
    }
    return nanotime_inner()
}

//x:linkname time_runtime_is_bubbled time.runtimeIsBubbled
function time_runtime_is_bubbled() -> boolean {
    return getg_inner().bubble != nil
}

// A timer is a potentially repeating trigger for calling t.f(t.arg, t.seq).
// Timers are allocated by client code, often as part of other data structures.
// Each P has a heap of pointers to timers that it manages.
// A timer is expected to be used by only one client task at a time,
// but there will be concurrent access by the P managing that timer.
// Timer accesses are protected by the lock t.mu, with a snapshot of
// t's state bits published in t.astate to enable certain fast paths to make
// decisions about a timer without acquiring the lock.
struct Timer {
    mu: Mutex_inner,
    astate: atomic::Uint8,
    state: uint8,
    is_chan: boolean,
    is_fake: boolean,
    blocked: uint32,
    rand: uint32,
    when: int64,
    period: int64,
    f: (any, uintptr, int64) -> unit,
    arg: any,
    seq: uintptr,
    ts: &Timers,
    send_lock: Mutex_inner,
    is_sending: atomic::Int32,
}

// Timer.init initializes a newly allocated timer t.
// Any code that allocates a timer must call t.init before using it.
// The arg and f can be set during init, or they can be nil in init
// and set by a future call to t.modify.
function (mutable t: &Timer).init(f: (any, uintptr, int64) -> unit, arg: any) {
    lock_init(&t.mu, LOCK_RANK_TIMER)
    t.f = f
    t.arg = arg
}

// A timers is a per-P set of timers.
struct Timers {
    mu: Mutex_inner,
    heap: [TimerWhen],
    len: atomic::Uint32,
    zombies: atomic::Int32,
    race_ctx: uintptr,
    min_when_heap: atomic::Int64,
    min_when_modified: atomic::Int64,
}

struct TimerWhen {
    timer: &Timer,
    when: int64,
}

// TimerWhen.less reports whether tw is less than other.
function (tw: TimerWhen).less(other: TimerWhen) -> boolean {
    when {
        tw.when < other.when => {
            return true
        }
        tw.when > other.when => {
            return false
        }
        _ => {
            return tw.timer.rand < other.timer.rand
        }
    }
}

function (mutable ts: &Timers).lock() {
    lock_inner(&ts.mu)
}

function (mutable ts: &Timers).unlock() {
    ts.len.store(ts.heap.length() as uint32)
    unlock_inner(&ts.mu)
}

// TIMER_HEAPED is set when the timer is stored in some P's heap.
const TIMER_HEAPED: uint8 = 1

// TIMER_MODIFIED is set when t.when has been modified
// but the heap's heap[i].when entry still needs to be updated.
// That change waits until the heap in which
// the timer appears can be locked and rearranged.
// timerModified is only set when timerHeaped is also set.
const TIMER_MODIFIED: uint8 = 2

// TIMER_ZOMBIE is set when the timer has been stopped
// but is still present in some P's heap.
// Only set when timerHeaped is also set.
// It is possible for timerModified and timerZombie to both
// be set, meaning that the timer was modified and then stopped.
// A timer sending to a channel may be placed in timerZombie
// to take it out of the heap even though the timer is not stopped,
// as long as nothing is reading from the channel.
const TIMER_ZOMBIE: uint8 = 4

// TIMER_DEBUG enables printing a textual debug trace of all timer operations to stderr.
const TIMER_DEBUG = false

function (mutable t: &Timer).trace(op: string) {
    if TIMER_DEBUG {
        t.trace1(op)
    }
}

function (t: &Timer).trace1(op: string) {
    if not TIMER_DEBUG {
        return
    }
    let mutable bits = ([string; 4]) { "h", "m", "z", "c" }
    for i in 0..<3 {
        if t.state & (1 << i) == 0 {
            bits[i] = "-"
        }
    }
    if not t.is_chan {
        bits[3] = "-"
    }
    print("T ", t, " ", bits[0], bits[1], bits[2], bits[3], " b=", t.blocked, " ", op, "\n")
}

function (ts: &Timers).trace(op: string) {
    if TIMER_DEBUG {
        println("TS", ts, op)
    }
}

// Timer.lock locks the timer, allowing reading or writing any of the timer fields.
function (mutable t: &Timer).lock() {
    lock_inner(&t.mu)
    t.trace("lock")
}

// Timer.unlock updates t.astate and unlocks the timer.
function (mutable t: &Timer).unlock() {
    t.trace("unlock")
    t.astate.store(t.state)
    unlock_inner(&t.mu)
}

// Timer.hchan returns the channel in t.arg.
// t must be a timer with a channel.
function (mutable t: &Timer).hchan() -> &Hchan {
    if not t.is_chan {
        bad_timer()
    }
    return eface_of(&t.arg).data as &Hchan
}

// Timer.update_heap updates t as directed by t.state, updating t.state
// and returning a bool indicating whether the state (and ts.heap[0].when) changed.
// The caller must hold t's lock, or the world can be stopped instead.
// The timer set t.ts must be non-nil and locked, t must be t.ts.heap[0], and updateHeap
// takes care of moving t within the timers heap to preserve the heap invariants.
// If ts == nil, then t must not be in a heap (or is in a heap that is
// temporarily not maintaining its invariant, such as during timers.adjust).
function (mutable t: &Timer).update_heap() -> boolean {
    assert_world_stopped_or_lock_held(&t.mu)
    t.trace("updateHeap")
    let mutable ts = t.ts
    if ts == nil or t != ts.heap[0].timer {
        bad_timer()
    }
    assert_lock_held(&ts.mu)
    if t.state & TIMER_ZOMBIE != 0 {
        t.state &= ~((TIMER_HEAPED | TIMER_ZOMBIE | TIMER_MODIFIED) as byte)
        ts.zombies.add(-1)
        ts.delete_min()
        return true
    }
    if t.state & TIMER_MODIFIED != 0 {
        t.state &= ~(TIMER_MODIFIED as byte)
        ts.heap[0].when = t.when
        ts.sift_down(0)
        ts.update_min_when_heap()
        return true
    }
    return false
}

// MAX_WHEN is the maximum value for timer's when field.
const MAX_WHEN = (1 << 63) - 1

// VERIFY_TIMERS can be set to true to add debugging checks that the
// timer heaps are valid.
const VERIFY_TIMERS = false

// time_sleep puts the current task to sleep for at least ns nanoseconds.
//x:linkname time_sleep time.Sleep
function time_sleep(ns: int64) {
    if ns <= 0 {
        return
    }
    let mutable gp = getg_inner()
    let mutable t = gp.timer
    if t == nil {
        t = &Timer {}
        t.init(goroutine_ready, gp)
        if gp.bubble != nil {
            t.is_fake = true
        }
        gp.timer = t
    }
    let mutable now: int64 = 0
    {
        let bubble = gp.bubble
        if bubble != nil {
            now = bubble.now
        } else {
            now = nanotime_inner()
        }
    }
    let mutable when_val = now + ns
    if when_val < 0 {
        when_val = MAX_WHEN
    }
    gp.sleep_when = when_val
    if t.is_fake {
        reset_for_sleep(gp, nil)
        gopark(nil, nil, WAIT_REASON_SLEEP, TRACE_BLOCK_SLEEP, 1)
    } else {
        gopark(reset_for_sleep, nil, WAIT_REASON_SLEEP, TRACE_BLOCK_SLEEP, 1)
    }
}

//x:linkname reset_for_sleep runtime.resetForSleep
// reset_for_sleep is called after the task is parked for timeSleep.
// We can't call timer.reset in timeSleep itself because if this is a short
// sleep and there are many tasks then the P can wind up running the
// timer function, goroutineReady, before the task has been parked.
function reset_for_sleep(mutable gp: &G_inner, _: unsafe::Pointer) -> boolean {
    gp.timer.reset(gp.sleep_when, 0)
    return true
}

// A timeTimer is a runtime-allocated time.Timer or time.Ticker
// with the additional runtime state following it.
// The runtime state is inaccessible to package time.
struct TimeTimer_inner {
    c: unsafe::Pointer,
    init: boolean,
    timer: Timer,
}

function (self_recv: &TimeTimer_inner).hchan() -> &Hchan {
    return self_recv.timer.hchan()
}

function (self_recv: &TimeTimer_inner).lock() {
    self_recv.timer.lock()
}

function (self_recv: &TimeTimer_inner).maybe_add() {
    self_recv.timer.maybe_add()
}

function (self_recv: &TimeTimer_inner).maybe_run_chan(c: &Hchan) {
    self_recv.timer.maybe_run_chan(c)
}

function (self_recv: &TimeTimer_inner).modify(when_val: int64, period: int64, f: (any, uintptr, int64) -> unit, arg: any, seq: uintptr) -> boolean {
    return self_recv.timer.modify(when_val, period, f, arg, seq)
}

function (self_recv: &TimeTimer_inner).needs_add() -> boolean {
    return self_recv.timer.needs_add()
}

function (self_recv: &TimeTimer_inner).reset(when_val: int64, period: int64) -> boolean {
    return self_recv.timer.reset(when_val, period)
}

function (self_recv: &TimeTimer_inner).stop() -> boolean {
    return self_recv.timer.stop()
}

function (self_recv: &TimeTimer_inner).trace(op: string) {
    self_recv.timer.trace(op)
}

function (self_recv: &TimeTimer_inner).trace1(op: string) {
    self_recv.timer.trace1(op)
}

function (self_recv: &TimeTimer_inner).unlock() {
    self_recv.timer.unlock()
}

function (self_recv: &TimeTimer_inner).unlock_and_run(now: int64, bubble: &SynctestBubble) {
    self_recv.timer.unlock_and_run(now, bubble)
}

function (self_recv: &TimeTimer_inner).update_heap() -> boolean {
    return self_recv.timer.update_heap()
}

// new_timer allocates and returns a new time.Timer or time.Ticker (same layout)
// with the given parameters.
//x:linkname new_timer time.newTimer
function new_timer(when_val: int64, period: int64, f: (any, uintptr, int64) -> unit, arg: any, mutable c: &Hchan) -> &TimeTimer_inner {
    let mutable t = &TimeTimer_inner {}
    t.timer.init(nil, nil)
    t.timer.trace("new")
    if RACEENABLED_inner {
        racerelease((&t.timer) as unsafe::Pointer)
    }
    if c != nil {
        lock_init(&t.timer.send_lock, LOCK_RANK_TIMER_SEND)
        t.timer.is_chan = true
        c.timer = &t.timer
        if c.dataqsiz == 0 {
            throw("invalid timer channel: no capacity")
        }
    }
    {
        let bubble = getg_inner().bubble
        if bubble != nil {
            t.timer.is_fake = true
        }
    }
    t.timer.modify(when_val, period, f, arg, 0)
    t.init = true
    return t
}

// stop_timer stops a timer.
// It reports whether t was stopped before being run.
//x:linkname stop_timer time.stopTimer
function stop_timer(mutable t: &TimeTimer_inner) -> boolean {
    if t.timer.is_fake and getg_inner().bubble == nil {
        fatal("stop of synctest timer from outside bubble")
    }
    return t.timer.stop()
}

// reset_timer resets an inactive timer, adding it to the timer heap.
// Reports whether the timer was modified before it was run.
//x:linkname reset_timer time.resetTimer
function reset_timer(mutable t: &TimeTimer_inner, when_val: int64, period: int64) -> boolean {
    if RACEENABLED_inner {
        racerelease((&t.timer) as unsafe::Pointer)
    }
    if t.timer.is_fake and getg_inner().bubble == nil {
        fatal("reset of synctest timer from outside bubble")
    }
    return t.timer.reset(when_val, period)
}

//x:linkname goroutine_ready runtime.goroutineReady
// Ready the task arg.
function goroutine_ready(arg: any, _: uintptr, _: int64) {
    goready(assert_as<&G_inner>(arg), 0)
}

// Timers.add_heap adds t to the timers heap.
// The caller must hold ts.lock or the world must be stopped.
// The caller must also have checked that t belongs in the heap.
// Callers that are not sure can call t.maybeAdd instead,
// but note that maybeAdd has different locking requirements.
function (mutable ts: &Timers).add_heap(mutable t: &Timer) {
    assert_world_stopped_or_lock_held(&ts.mu)
    if netpoll_inited.load() == 0 {
        netpoll_generic_init_inner()
    }
    if t.ts != nil {
        throw("ts set in timer")
    }
    t.ts = ts
    ts.heap = ts.heap.appending(TimerWhen { timer: t, when: t.when })
    ts.sift_up(ts.heap.length() - 1)
    if t == ts.heap[0].timer {
        ts.update_min_when_heap()
    }
}

// Timer.stop stops the timer t. It may be on some other P, so we can't
// actually remove it from the timers heap. We can only mark it as stopped.
// It will be removed in due course by the P whose heap it is on.
// Reports whether the timer was stopped before it was run.
function (mutable t: &Timer).stop() -> boolean {
    if t.is_chan {
        lock_inner(&t.send_lock)
    }
    t.lock()
    t.trace("stop")
    if t.state & TIMER_HEAPED != 0 {
        t.state |= TIMER_MODIFIED
        if t.state & TIMER_ZOMBIE == 0 {
            t.state |= TIMER_ZOMBIE
            t.ts.zombies.add(1)
        }
    }
    let mutable pending = t.when > 0
    t.when = 0
    if t.is_chan {
        t.seq += 1
        if t.period == 0 and t.is_sending.load() > 0 {
            pending = true
        }
    }
    t.unlock()
    if t.is_chan {
        unlock_inner(&t.send_lock)
        if timerchandrain(t.hchan()) {
            pending = true
        }
    }
    return pending
}

// Timers.delete_min removes timer 0 from ts.
// ts must be locked.
function (mutable ts: &Timers).delete_min() {
    assert_lock_held(&ts.mu)
    let mutable t = ts.heap[0].timer
    if t.ts != ts {
        throw("wrong timers")
    }
    t.ts = nil
    let last = ts.heap.length() - 1
    if last > 0 {
        ts.heap[0] = ts.heap[last]
    }
    ts.heap[last] = TimerWhen {}
    ts.heap = ts.heap[..<last]
    if last > 0 {
        ts.sift_down(0)
    }
    ts.update_min_when_heap()
    if last == 0 {
        ts.min_when_modified.store(0)
    }
}

// Timer.modify modifies an existing timer.
// This is called by the netpoll code or time.Ticker.Reset or time.Timer.Reset.
// Reports whether the timer was modified before it was run.
// If f == nil, then t.f, t.arg, and t.seq are not modified.
function (mutable t: &Timer).modify(when_val: int64, period: int64, f: (any, uintptr, int64) -> unit, arg: any, seq: uintptr) -> boolean {
    if when_val <= 0 {
        throw("timer when must be positive")
    }
    if period < 0 {
        throw("timer period must be non-negative")
    }
    if t.is_chan {
        lock_inner(&t.send_lock)
    }
    t.lock()
    t.trace("modify")
    let old_period = t.period
    t.period = period
    if f != nil {
        t.f = f
        t.arg = arg
        t.seq = seq
    }
    let mutable wake = false
    let mutable pending = t.when > 0
    t.when = when_val
    if t.state & TIMER_HEAPED != 0 {
        t.state |= TIMER_MODIFIED
        if t.state & TIMER_ZOMBIE != 0 {
            t.ts.zombies.add(-1)
            t.state &= ~(TIMER_ZOMBIE as byte)
        }
        {
            let min = t.ts.min_when_modified.load()
            if min == 0 or when_val < min {
                wake = true
                t.astate.store(t.state)
                t.ts.update_min_when_modified(when_val)
            }
        }
    }
    let add = t.needs_add()
    if add and t.is_fake {
        let bubble = getg_inner().bubble
        if bubble == nil {
            throw("fake timer executing with no bubble")
        }
        if t.state & TIMER_HEAPED == 0 and when_val <= bubble.now {
            systemstack(function() {
                if t.is_chan {
                    unlock_inner(&t.send_lock)
                }
                t.unlock_and_run(bubble.now, bubble)
            })
            return pending
        }
    }
    if t.is_chan {
        t.seq += 1
        if old_period == 0 and t.is_sending.load() > 0 {
            pending = true
        }
    }
    t.unlock()
    if t.is_chan {
        if timerchandrain(t.hchan()) {
            pending = true
        }
        unlock_inner(&t.send_lock)
    }
    if add {
        t.maybe_add()
    }
    if wake {
        wake_net_poller(when_val)
    }
    return pending
}

// Timer.needs_add reports whether t needs to be added to a timers heap.
// t must be locked.
function (mutable t: &Timer).needs_add() -> boolean {
    assert_lock_held(&t.mu)
    let need = t.state & TIMER_HEAPED == 0 and t.when > 0 and (not t.is_chan or t.blocked > 0)
    if need {
        t.trace("needsAdd+")
    } else {
        t.trace("needsAdd-")
    }
    return need
}

// Timer.maybe_add adds t to the local timers heap if it needs to be in a heap.
// The caller must not hold t's lock nor any timers heap lock.
// The caller probably just unlocked t, but that lock must be dropped
// in order to acquire a ts.lock, to avoid lock inversions.
// (timers.adjust holds ts.lock while acquiring each t's lock,
// so we cannot hold any t's lock while acquiring ts.lock).
// Strictly speaking it *might* be okay to hold t.lock and
// acquire ts.lock at the same time, because we know that
// t is not in any ts.heap, so nothing holding a ts.lock would
// be acquiring the t.lock at the same time, meaning there
// isn't a possible deadlock. But it is easier and safer not to be
// too clever and respect the static ordering.
// (If we don't, we have to change the static lock checking of t and ts.)
// Concurrent calls to time.Timer.Reset or blockTimerChan
// may result in concurrent calls to t.maybeAdd,
// so we cannot assume that t is not in a heap on entry to t.maybeAdd.
function (mutable t: &Timer).maybe_add() {
    let mp = acquirem_inner()
    let mutable ts: &Timers = nil
    if t.is_fake {
        let mutable bubble = getg_inner().bubble
        if bubble == nil {
            throw("invalid timer: fake time but no syncgroup")
        }
        ts = &bubble.timers
    } else {
        ts = &mp.p.ptr().timers
    }
    ts.lock()
    ts.clean_head()
    t.lock()
    t.trace("maybeAdd")
    let mutable when_val = 0 as int64
    let mutable wake = false
    if t.needs_add() {
        if t.is_fake {
            t.rand = cheaprand_inner()
        }
        t.state |= TIMER_HEAPED
        when_val = t.when
        let wake_time = ts.wake_time()
        wake = wake_time == 0 or when_val < wake_time
        ts.add_heap(t)
    }
    t.unlock()
    ts.unlock()
    releasem_inner(mp)
    if wake {
        wake_net_poller(when_val)
    }
}

// Timer.reset resets the time when a timer should fire.
// If used for an inactive timer, the timer will become active.
// Reports whether the timer was active and was stopped.
function (mutable t: &Timer).reset(when_val: int64, period: int64) -> boolean {
    return t.modify(when_val, period, nil, nil, 0)
}

// Timers.clean_head cleans up the head of the timer queue. This speeds up
// programs that create and delete timers; leaving them in the heap
// slows down heap operations.
// The caller must have locked ts.
function (mutable ts: &Timers).clean_head() {
    ts.trace("cleanHead")
    assert_lock_held(&ts.mu)
    let gp = getg_inner()
    loop {
        if ts.heap.length() == 0 {
            return
        }
        if gp.preempt_stop {
            return
        }
        let n = ts.heap.length()
        {
            let mutable t = ts.heap[n - 1].timer
            if t.astate.load() & TIMER_ZOMBIE != 0 {
                t.lock()
                if t.state & TIMER_ZOMBIE != 0 {
                    t.state &= ~((TIMER_HEAPED | TIMER_ZOMBIE | TIMER_MODIFIED) as byte)
                    t.ts = nil
                    ts.zombies.add(-1)
                    ts.heap[n - 1] = TimerWhen {}
                    ts.heap = ts.heap[..<n - 1]
                }
                t.unlock()
                continue
            }
        }
        let mutable t = ts.heap[0].timer
        if t.ts != ts {
            throw("bad ts")
        }
        if t.astate.load() & (TIMER_MODIFIED | TIMER_ZOMBIE) == 0 {
            return
        }
        t.lock()
        let updated = t.update_heap()
        t.unlock()
        if not updated {
            return
        }
    }
}

// Timers.take moves any timers from src into ts
// and then clears the timer state from src,
// because src is being destroyed.
// The caller must not have locked either timers.
// For now this is only called when the world is stopped.
function (mutable ts: &Timers).take(mutable src: &Timers) {
    ts.trace("take")
    assert_world_stopped()
    if src.heap.length() > 0 {
        for tw in src.heap {
            let mutable t = tw.timer
            t.ts = nil
            if t.state & TIMER_ZOMBIE != 0 {
                t.state &= ~((TIMER_HEAPED | TIMER_ZOMBIE | TIMER_MODIFIED) as byte)
            } else {
                t.state &= ~(TIMER_MODIFIED as byte)
                ts.add_heap(t)
            }
        }
        src.heap = nil
        src.zombies.store(0)
        src.min_when_heap.store(0)
        src.min_when_modified.store(0)
        src.len.store(0)
        ts.len.store(ts.heap.length() as uint32)
    }
}

// Timers.adjust looks through the timers in ts.heap for
// any timers that have been modified to run earlier, and puts them in
// the correct place in the heap. While looking for those timers,
// it also moves timers that have been modified to run later,
// and removes deleted timers. The caller must have locked ts.
function (mutable ts: &Timers).adjust(now: int64, force: boolean) {
    ts.trace("adjust")
    assert_lock_held(&ts.mu)
    if not force {
        let first = ts.min_when_modified.load()
        if first == 0 or first > now {
            if VERIFY_TIMERS {
                ts.verify()
            }
            return
        }
    }
    ts.min_when_heap.store(ts.wake_time())
    ts.min_when_modified.store(0)
    let mutable changed = false
    {
        let mutable i = 0
        while i < ts.heap.length() {
            let mutable tw = &ts.heap[i]
            let mutable t = tw.timer
            if t.ts != ts {
                throw("bad ts")
            }
            if t.astate.load() & (TIMER_MODIFIED | TIMER_ZOMBIE) == 0 {
                i += 1
                continue
            }
            t.lock()
            when {
                t.state & TIMER_HEAPED == 0 => {
                    bad_timer()
                }
                t.state & TIMER_ZOMBIE != 0 => {
                    ts.zombies.add(-1)
                    t.state &= ~((TIMER_HEAPED | TIMER_ZOMBIE | TIMER_MODIFIED) as byte)
                    let n = ts.heap.length()
                    ts.heap[i] = ts.heap[n - 1]
                    ts.heap[n - 1] = TimerWhen {}
                    ts.heap = ts.heap[..<n - 1]
                    t.ts = nil
                    i -= 1
                    changed = true
                }
                t.state & TIMER_MODIFIED != 0 => {
                    tw.when = t.when
                    t.state &= ~(TIMER_MODIFIED as byte)
                    changed = true
                }
            }
            t.unlock()
            i += 1
        }
    }
    if changed {
        ts.init_heap()
    }
    ts.update_min_when_heap()
    if VERIFY_TIMERS {
        ts.verify()
    }
}

// Timers.wake_time looks at ts's timers and returns the time when we
// should wake up the netpoller. It returns 0 if there are no timers.
// This function is invoked when dropping a P, so it must run without
// any write barriers.
//x:nowritebarrierrec
function (mutable ts: &Timers).wake_time() -> int64 {
    let next_when = ts.min_when_modified.load()
    let mutable when_val = ts.min_when_heap.load()
    if when_val == 0 or (next_when != 0 and next_when < when_val) {
        when_val = next_when
    }
    return when_val
}

// Timers.check runs any timers in ts that are ready.
// If now is not 0 it is the current time.
// It returns the passed time or the current time if now was passed as 0.
// and the time when the next timer should run or 0 if there is no next timer,
// and reports whether it ran any timers.
// If the time when the next timer should run is not 0,
// it is always larger than the returned time.
// We pass now in and out to avoid extra calls of nanotime.
//x:yeswritebarrierrec
function (mutable ts: &Timers).check(mutable now: int64, bubble: &SynctestBubble) -> (int64, int64, boolean) {
    let mutable poll_until: int64 = 0
    let mutable ran: boolean = false
    ts.trace("check")
    let next = ts.wake_time()
    if next == 0 {
        return (now, 0, false)
    }
    if now == 0 {
        now = nanotime_inner()
    }
    let zombies = ts.zombies.load()
    if zombies < 0 {
        bad_timer()
    }
    let mutable force = ts == &getg_inner().m.p.ptr().timers and zombies as integer > (ts.len.load() as integer) / 4
    if now < next and not force {
        return (now, next, false)
    }
    ts.lock()
    if ts.heap.length() > 0 {
        ts.adjust(now, false)
        while ts.heap.length() > 0 {
            {
                let tw = ts.run(now, bubble)
                if tw != 0 {
                    if tw > 0 {
                        poll_until = tw
                    }
                    break
                }
            }
            ran = true
        }
        force = ts == &getg_inner().m.p.ptr().timers and ts.zombies.load() as integer > (ts.len.load() as integer) / 4
        if force {
            ts.adjust(now, true)
        }
    }
    ts.unlock()
    return (now, poll_until, ran)
}

// Timers.run examines the first timer in ts. If it is ready based on now,
// it runs the timer and removes or updates it.
// Returns 0 if it ran a timer, -1 if there are no more timers, or the time
// when the first timer should run.
// The caller must have locked ts.
// If a timer is run, this will temporarily unlock ts.
//x:systemstack
function (mutable ts: &Timers).run(now: int64, bubble: &SynctestBubble) -> int64 {
    ts.trace("run")
    assert_lock_held(&ts.mu)
    label 'redo:
    if ts.heap.length() == 0 {
        return -1
    }
    let tw = ts.heap[0]
    let mutable t = tw.timer
    if t.ts != ts {
        throw("bad ts")
    }
    if t.astate.load() & (TIMER_MODIFIED | TIMER_ZOMBIE) == 0 and tw.when > now {
        return tw.when
    }
    t.lock()
    if t.update_heap() {
        t.unlock()
        jump 'redo
    }
    if t.state & TIMER_HEAPED == 0 or t.state & TIMER_MODIFIED != 0 {
        bad_timer()
    }
    if t.when > now {
        t.unlock()
        return t.when
    }
    t.unlock_and_run(now, bubble)
    assert_lock_held(&ts.mu)
    return 0
}

// Timer.unlock_and_run unlocks and runs the timer t (which must be locked).
// If t is in a timer set (t.ts != nil), the caller must also have locked the timer set,
// and this call will temporarily unlock the timer set while running the timer function.
// unlockAndRun returns with t unlocked and t.ts (re-)locked.
//x:systemstack
function (mutable t: &Timer).unlock_and_run(now: int64, mutable bubble: &SynctestBubble) {
    t.trace("unlockAndRun")
    assert_lock_held(&t.mu)
    if t.ts != nil {
        assert_lock_held(&t.ts.mu)
    }
    if RACEENABLED_inner {
        let mutable ts_local = &getg_inner().m.p.ptr().timers
        if ts_local.race_ctx == 0 {
            ts_local.race_ctx = racegostart(abi::func_pcabi_internal((&Timers)::run) + sys::PC_QUANTUM)
        }
        raceacquirectx(ts_local.race_ctx, t as unsafe::Pointer)
    }
    if t.state & (TIMER_MODIFIED | TIMER_ZOMBIE) != 0 {
        bad_timer()
    }
    let mutable f = t.f
    let arg = t.arg
    let seq = t.seq
    let mutable next: int64 = 0
    let delay = now - t.when
    if t.period > 0 {
        next = t.when + t.period * (1 + delay / t.period)
        if next < 0 {
            next = MAX_WHEN
        }
    } else {
        next = 0
    }
    let mutable ts = t.ts
    t.when = next
    if t.state & TIMER_HEAPED != 0 {
        t.state |= TIMER_MODIFIED
        if next == 0 {
            t.state |= TIMER_ZOMBIE
            t.ts.zombies.add(1)
        }
        t.update_heap()
    }
    if t.is_chan and t.period == 0 {
        if t.is_sending.add(1) < 0 {
            throw("too many concurrent timer firings")
        }
    }
    t.unlock()
    if RACEENABLED_inner {
        let mutable gp = getg_inner()
        if gp.racectx != 0 {
            throw("unexpected racectx")
        }
        gp.racectx = gp.m.p.ptr().timers.race_ctx
    }
    if ts != nil {
        ts.unlock()
    }
    if bubble != nil {
        let mutable gp = getg_inner()
        if gp.bubble != nil {
            throw("unexpected syncgroup set")
        }
        gp.bubble = bubble
        bubble.changegstatus(gp, GDEAD, GRUNNING)
    }
    if t.is_chan {
        lock_inner(&t.send_lock)
        if t.period == 0 {
            if t.is_sending.add(-1) < 0 {
                throw("mismatched isSending updates")
            }
        }
        if t.seq != seq {
            f = function(_: any, _: uintptr, _: int64) {
            }
        }
    }
    f(arg, seq, delay)
    if t.is_chan {
        unlock_inner(&t.send_lock)
    }
    if bubble != nil {
        let mutable gp = getg_inner()
        bubble.changegstatus(gp, GRUNNING, GDEAD)
        if RACEENABLED_inner {
            racereleasemergeg(gp, bubble.raceaddr())
        }
        gp.bubble = nil
    }
    if ts != nil {
        ts.lock()
    }
    if RACEENABLED_inner {
        let mutable gp = getg_inner()
        gp.racectx = 0
    }
}

// Timers.verify verifies that the timer heap is in a valid state.
// This is only for debugging, and is only called if verifyTimers is true.
// The caller must have locked ts.
function (mutable ts: &Timers).verify() {
    assert_lock_held(&ts.mu)
    for (i, tw) in ts.heap {
        if i == 0 {
            continue
        }
        let p = (((i - 1) as uint) / TIMER_HEAP_N) as integer
        if tw.less(ts.heap[p]) {
            print("bad timer heap at ", i, ": ", p, ": ", ts.heap[p].when, ", ", i, ": ", tw.when, "\n")
            throw("bad timer heap")
        }
    }
    {
        let n = ts.len.load() as integer
        if ts.heap.length() != n {
            println("timer heap len", ts.heap.length(), "!= atomic len", n)
            throw("bad timer heap len")
        }
    }
}

// Timers.update_min_when_heap sets ts.minWhenHeap to ts.heap[0].when.
// The caller must have locked ts or the world must be stopped.
function (mutable ts: &Timers).update_min_when_heap() {
    assert_world_stopped_or_lock_held(&ts.mu)
    if ts.heap.length() == 0 {
        ts.min_when_heap.store(0)
    } else {
        ts.min_when_heap.store(ts.heap[0].when)
    }
}

// Timers.update_min_when_modified updates ts.minWhenModified to be <= when.
// ts need not be (and usually is not) locked.
function (mutable ts: &Timers).update_min_when_modified(when_val: int64) {
    loop {
        let old = ts.min_when_modified.load()
        if old != 0 and old < when_val {
            return
        }
        if ts.min_when_modified.compare_and_swap(old, when_val) {
            return
        }
    }
}

//x:linkname time_sleep_until runtime.timeSleepUntil
// time_sleep_until returns the time when the next timer should fire. Returns
// maxWhen if there are no timers.
// This is only called by sysmon and checkdead.
function time_sleep_until() -> int64 {
    let mutable next = MAX_WHEN as int64
    lock_inner(&allp_lock)
    for pp in allp {
        if pp == nil {
            continue
        }
        {
            let w = pp.timers.wake_time()
            if w != 0 {
                next = min(next, w)
            }
        }
    }
    unlock_inner(&allp_lock)
    return next
}

const TIMER_HEAP_N = 4

// Timers.sift_up puts the timer at position i in the right place
// in the heap by moving it up toward the top of the heap.
function (ts: &Timers).sift_up(mutable i: integer) {
    let mutable heap = ts.heap
    if i >= heap.length() {
        bad_timer()
    }
    let tw = heap[i]
    if tw.when <= 0 {
        bad_timer()
    }
    while i > 0 {
        let p = (((i - 1) as uint) / TIMER_HEAP_N) as integer
        if not tw.less(heap[p]) {
            break
        }
        heap[i] = heap[p]
        i = p
    }
    if heap[i].timer != tw.timer {
        heap[i] = tw
    }
}

// Timers.sift_down puts the timer at position i in the right place
// in the heap by moving it down toward the bottom of the heap.
function (ts: &Timers).sift_down(mutable i: integer) {
    let mutable heap = ts.heap
    let n = heap.length()
    if i >= n {
        bad_timer()
    }
    if i * TIMER_HEAP_N + 1 >= n {
        return
    }
    let tw = heap[i]
    if tw.when <= 0 {
        bad_timer()
    }
    loop {
        let left_child = i * TIMER_HEAP_N + 1
        if left_child >= n {
            break
        }
        let mutable w = tw
        let mutable c = -1
        for (j, tw) in heap[left_child..<min(left_child + TIMER_HEAP_N, n)] {
            if tw.less(w) {
                w = tw
                c = left_child + j
            }
        }
        if c < 0 {
            break
        }
        heap[i] = heap[c]
        i = c
    }
    if heap[i].timer != tw.timer {
        heap[i] = tw
    }
}

// Timers.init_heap reestablishes the heap order in the slice ts.heap.
// It takes O(n) time for n=ts.heap.length(), not the O(n log n) of n repeated add operations.
function (mutable ts: &Timers).init_heap() {
    if ts.heap.length() <= 1 {
        return
    }
    {
        let mutable i = (((ts.heap.length() - 1 - 1) as uint) / TIMER_HEAP_N) as integer
        while i >= 0 {
            ts.sift_down(i)
            i -= 1
        }
    }
}

//x:linkname bad_timer runtime.badTimer
// bad_timer is called if the timer data structures have been corrupted,
// presumably due to racy use by the program. We panic here rather than
// panicking due to invalid slice access while holding locks.
// See issue #25686.
function bad_timer() {
    throw("timer data corruption")
}

// Timer.maybe_run_chan checks whether the timer needs to run
// to send a value to its associated channel. If so, it does.
// The timer must not be locked.
function (mutable t: &Timer).maybe_run_chan(c: &Hchan) {
    if t.is_fake and getg_inner().bubble != c.bubble {
        fatal("synctest timer accessed from outside bubble")
    }
    if t.astate.load() & TIMER_HEAPED != 0 {
        return
    }
    t.lock()
    let mutable now = nanotime_inner()
    if t.is_fake {
        now = getg_inner().bubble.now
    }
    if t.state & TIMER_HEAPED != 0 or t.when == 0 or t.when > now {
        t.trace("maybeRunChan-")
        t.unlock()
        return
    }
    t.trace("maybeRunChan+")
    systemstack(function() {
        t.unlock_and_run(now, c.bubble)
    })
}

//x:linkname block_timer_chan runtime.blockTimerChan
// block_timer_chan is called when a channel op has decided to block on c.
// The caller holds the channel lock for c and possibly other channels.
// blockTimerChan makes sure that c is in a timer heap,
// adding it if needed.
function block_timer_chan(c: &Hchan) {
    let mutable t = c.timer
    if t.is_fake and c.bubble != getg_inner().bubble {
        fatal("synctest timer accessed from outside bubble")
    }
    t.lock()
    t.trace("blockTimerChan")
    if not t.is_chan {
        bad_timer()
    }
    t.blocked += 1
    if t.state & TIMER_HEAPED != 0 and t.state & TIMER_ZOMBIE != 0 and t.when > 0 {
        t.state &= ~(TIMER_ZOMBIE as byte)
        t.ts.zombies.add(-1)
    }
    let add = t.needs_add()
    t.unlock()
    if add {
        t.maybe_add()
    }
}

//x:linkname unblock_timer_chan runtime.unblockTimerChan
// unblock_timer_chan is called when a channel op that was blocked on c
// is no longer blocked. Every call to blockTimerChan must be paired with
// a call to unblockTimerChan.
// The caller holds the channel lock for c and possibly other channels.
// unblockTimerChan removes c from the timer heap when nothing is
// blocked on it anymore.
function unblock_timer_chan(c: &Hchan) {
    let mutable t = c.timer
    t.lock()
    t.trace("unblockTimerChan")
    if not t.is_chan or t.blocked == 0 {
        bad_timer()
    }
    t.blocked -= 1
    if t.blocked == 0 and t.state & TIMER_HEAPED != 0 and t.state & TIMER_ZOMBIE == 0 {
        t.state |= TIMER_ZOMBIE
        t.ts.zombies.add(1)
    }
    t.unlock()
}
