// Copyright 2018 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
//go:build js && wasm

// Translated from go1.27.5 src/runtime/lock_js.go
module runtime

import internal.runtime.sys
import unsafe as _

const MUTEX_UNLOCKED = 0

const MUTEX_LOCKED = 1

const NOTE_CLEARED = 0

const NOTE_WOKEN = 1

const NOTE_TIMEOUT = 2

const ACTIVE_SPIN = 4

const ACTIVE_SPIN_CNT = 30

const PASSIVE_SPIN = 1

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

//go:linkname all_deadline_notes runtime.allDeadlineNotes
// Linked list of notes with a deadline.
let mutable all_deadline_notes: &Note

function noteclear(mutable n: &Note) {
    n.status = NOTE_CLEARED
}

function notewakeup(mutable n: &Note) {
    if n.status == NOTE_WOKEN {
        throw("notewakeup - double wakeup")
    }
    let cleared = n.status == NOTE_CLEARED
    n.status = NOTE_WOKEN
    if cleared {
        goready(n.gp, 1)
    }
}

function notesleep(n: &Note) {
    throw("notesleep not supported by js")
}

function notetsleep(n: &Note, ns: int64) -> boolean {
    throw("notetsleep not supported by js")
    return false
}

// same as runtime·notetsleep, but called on user g (not g0)
function notetsleepg(mutable n: &Note, ns: int64) -> boolean {
    let gp = getg()
    if gp == gp.m.g0 {
        throw("notetsleepg on g0")
    }
    if ns >= 0 {
        let deadline = nanotime() + ns
        let mutable delay = ns / 1000000 + 1
        if delay > (1 << 31) - 1 {
            delay = (1 << 31) - 1
        }
        let id = schedule_timeout_event(delay)
        n.gp = gp
        n.deadline = deadline
        if all_deadline_notes != nil {
            all_deadline_notes.allprev = n
        }
        n.allnext = all_deadline_notes
        all_deadline_notes = n
        gopark(nil, nil, WAIT_REASON_SLEEP, TRACE_BLOCK_SLEEP, 1)
        clear_timeout_event(id)
        n.gp = nil
        n.deadline = 0
        if n.allprev != nil {
            n.allprev.allnext = n.allnext
        }
        if all_deadline_notes == n {
            all_deadline_notes = n.allnext
        }
        n.allprev = nil
        n.allnext = nil
        return n.status == NOTE_WOKEN
    }
    while n.status != NOTE_WOKEN {
        n.gp = gp
        gopark(nil, nil, WAIT_REASON_ZERO, TRACE_BLOCK_GENERIC, 1)
        n.gp = nil
    }
    return true
}

//go:linkname check_timeouts runtime.checkTimeouts
// check_timeouts resumes tasks that are waiting on a note which has reached its deadline.
function check_timeouts() {
    let now = nanotime()
    {
        let mutable n = all_deadline_notes
        while n != nil {
            if n.status == NOTE_CLEARED and n.deadline != 0 and now >= n.deadline {
                n.status = NOTE_TIMEOUT
                goready(n.gp, 1)
            }
            n = n.allnext
        }
    }
}

// events is a stack of calls from JavaScript into Go.
let mutable events: [&Event]

struct Event {
    gp: &G,
    returned: boolean,
}

struct TimeoutEvent {
    id: int32,
    time: int64,
}

// TimeoutEvent.diff calculates the difference of the event's trigger time and x.
function (e: &TimeoutEvent).diff(x: int64) -> int64 {
    if e == nil {
        return 0
    }
    let mutable diff = x - idle_timeout.time
    if diff < 0 {
        diff = -diff
    }
    return diff
}

// TimeoutEvent.clear cancels this timeout event.
function (e: &TimeoutEvent).clear() {
    if e == nil {
        return
    }
    clear_timeout_event(e.id)
}

//go:linkname idle_timeout runtime.idleTimeout
// The timeout event started by beforeIdle.
let mutable idle_timeout: &TimeoutEvent

//go:linkname before_idle runtime.beforeIdle
// before_idle gets called by the scheduler if no task is awake.
// If we are not already handling an event, then we pause for an async event.
// If an event handler returned, we resume it and it will pause the execution.
// beforeIdle either returns the specific task to schedule next or
// indicates with otherReady that some task became ready.
// TODO(drchase): need to understand if write barriers are really okay in this context.
//go:yeswritebarrierrec
function before_idle(now: int64, poll_until: int64) -> (&G, boolean) {
    let mutable delay = (-1) as int64
    if poll_until != 0 {
        delay = (poll_until - now - 1) / 1e6 + 1
        if delay > 1e9 {
            delay = 1e9
        }
    }
    if delay > 0 and (idle_timeout == nil or idle_timeout.diff(poll_until) > 1e6) {
        idle_timeout.clear()
        idle_timeout = &TimeoutEvent { id: schedule_timeout_event(delay), time: poll_until }
    }
    if events.length() == 0 {
        concurrently { handle_async_event() }
        return (nil, true)
    }
    let e = events[events.length() - 1]
    if e.returned {
        return (e.gp, false)
    }
    return (nil, false)
}

//go:linkname idle_start runtime.idleStart
let mutable idle_start: int64

//go:linkname handle_async_event runtime.handleAsyncEvent
function handle_async_event() {
    idle_start = nanotime()
    pause(sys::get_caller_sp() - 16)
}

//go:linkname clear_idle_timeout runtime.clearIdleTimeout
// clear_idle_timeout clears our record of the timeout started by beforeIdle.
function clear_idle_timeout() {
    idle_timeout.clear()
    idle_timeout = nil
}

//go:linkname schedule_timeout_event runtime.scheduleTimeoutEvent
// schedule_timeout_event tells the WebAssembly environment to trigger an event after ms milliseconds.
// It returns a timer id that can be used with clearTimeoutEvent.
//go:wasmimport gojs runtime.scheduleTimeoutEvent
extern function schedule_timeout_event(ms: int64) -> int32

//go:linkname clear_timeout_event runtime.clearTimeoutEvent
// clear_timeout_event clears a timeout event scheduled by scheduleTimeoutEvent.
//go:wasmimport gojs runtime.clearTimeoutEvent
extern function clear_timeout_event(id: int32)

//go:linkname handle_event runtime.handleEvent
// handle_event gets invoked on a call from JavaScript into Go. It calls the event handler of the syscall/js package
// and then parks the handler task to allow other tasks to run before giving execution back to JavaScript.
// When no other task is awake any more, beforeIdle resumes the handler task. Now that the same task
// is running as was running when the call came in from JavaScript, execution can be safely passed back to JavaScript.
function handle_event() {
    sched.idle_time.add(nanotime() - idle_start)
    let mutable e = &Event { gp: getg(), returned: false }
    events = events.appending(e)
    if not event_handler() {
        clear_idle_timeout()
    }
    e.returned = true
    gopark(nil, nil, WAIT_REASON_ZERO, TRACE_BLOCK_GENERIC, 1)
    events[events.length() - 1] = nil
    events = events[..<events.length() - 1]
    idle_start = nanotime()
    pause(sys::get_caller_sp() - 16)
}

//go:linkname event_handler runtime.eventHandler
// event_handler retrieves and executes handlers for pending JavaScript events.
// It returns true if an event was handled.
let mutable event_handler: () -> boolean

//go:linkname set_event_handler syscall/js.setEventHandler
function set_event_handler(fn: () -> boolean) {
    event_handler = fn
}
