// Copyright 2009 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// This file implements runtime support for signal handling.

// X 0.0.1 — src/runtime/sigqueue_plan9.x
module runtime

import unsafe as _

const QSIZE = 64

let mutable sig: struct { q: NoteQueue, inuse: boolean, lock: Mutex_inner, note: Note, sleeping: boolean }

struct NoteData {
    s: [byte; ERRMAX],
    n: integer,
}

struct NoteQueue {
    lock: Mutex_inner,
    data: [NoteData; QSIZE],
    ri: integer,
    wi: integer,
    full: boolean,
}

// It is not allowed to allocate memory in the signal handler.
function (mutable q: &NoteQueue).push(item: &byte) -> boolean {
    lock_inner(&q.lock)
    if q.full {
        unlock_inner(&q.lock)
        return false
    }
    let s = gostringnocopy(item)
    q.data[q.wi].s[..].copy_from(s)
    q.data[q.wi].n = s.length()
    q.wi += 1
    if q.wi == QSIZE {
        q.wi = 0
    }
    if q.wi == q.ri {
        q.full = true
    }
    unlock_inner(&q.lock)
    return true
}

function (mutable q: &NoteQueue).pop() -> string {
    lock_inner(&q.lock)
    q.full = false
    if q.ri == q.wi {
        unlock_inner(&q.lock)
        return ""
    }
    let note = &q.data[q.ri]
    let item = note.s[..<note.n] as string
    q.ri += 1
    if q.ri == QSIZE {
        q.ri = 0
    }
    unlock_inner(&q.lock)
    return item
}

//x:linkname send_note runtime.sendNote
// Called from sighandler to send a signal back out of the signal handling thread.
// Reports whether the signal was sent. If not, the caller typically crashes the program.
function send_note(s: &byte) -> boolean {
    if not sig.inuse {
        return false
    }
    if not sig.q.push(s) {
        return false
    }
    lock_inner(&sig.lock)
    if sig.sleeping {
        sig.sleeping = false
        notewakeup(&sig.note)
    }
    unlock_inner(&sig.lock)
    return true
}

// Called to receive the next queued signal.
// Must only be called from a single task at a time.
//x:linkname signal_recv os/signal.signal_recv
function signal_recv() -> string {
    loop {
        let note = sig.q.pop()
        if note != "" {
            return note
        }
        lock_inner(&sig.lock)
        sig.sleeping = true
        noteclear(&sig.note)
        unlock_inner(&sig.lock)
        notetsleepg(&sig.note, -1)
    }
}

// signal_wait_until_idle waits until the signal delivery mechanism is idle.
// This is used to ensure that we do not drop a signal notification due
// to a race between disabling a signal and receiving a signal.
// This assumes that signal delivery has already been disabled for
// the signal(s) in question, and here we are just waiting to make sure
// that all the signals have been delivered to the user channels
// by the os/signal package.
//x:linkname signal_wait_until_idle os/signal.signalWaitUntilIdle
function signal_wait_until_idle() {
    loop {
        lock_inner(&sig.lock)
        let sleeping = sig.sleeping
        unlock_inner(&sig.lock)
        if sleeping {
            return
        }
        gosched()
    }
}

// Must only be called from a single task at a time.
//x:linkname signal_enable os/signal.signal_enable
function signal_enable(s: uint32) {
    if not sig.inuse {
        sig.inuse = true
        noteclear(&sig.note)
    }
}

// Must only be called from a single task at a time.
//x:linkname signal_disable os/signal.signal_disable
function signal_disable(s: uint32) {
}

// Must only be called from a single task at a time.
//x:linkname signal_ignore os/signal.signal_ignore
function signal_ignore(s: uint32) {
}

//x:linkname signal_ignored os/signal.signal_ignored
function signal_ignored(s: uint32) -> boolean {
    return false
}
