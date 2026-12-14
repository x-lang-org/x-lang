// Copyright 2013 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
//go:build plan9

// Translated from go1.27.5 src/runtime/netpoll_stub.go
module runtime

import internal.runtime.atomic

let mutable netpoll_inited = atomic::Uint32 {}

let mutable netpoll_stub_lock = Mutex {}

let mutable netpoll_note = Note {}

// netpollBroken, protected by netpollBrokenLock, avoids a double notewakeup.
let mutable netpoll_broken_lock = Mutex {}

let mutable netpoll_broken: boolean = false

function netpoll_generic_init() {
    netpoll_inited.store(1)
}

function netpoll_break() {
    lock(&netpoll_broken_lock)
    let broken = netpoll_broken
    netpoll_broken = true
    if not broken {
        notewakeup(&netpoll_note)
    }
    unlock(&netpoll_broken_lock)
}

// Polls for ready network connections.
// Returns a list of tasks that become runnable,
// and a delta to add to netpollWaiters.
// This must never return an empty list with a non-zero delta.
function netpoll(delay: int64) -> (GList, int32) {
    if delay != 0 {
        lock(&netpoll_stub_lock)
        lock(&netpoll_broken_lock)
        noteclear(&netpoll_note)
        netpoll_broken = false
        unlock(&netpoll_broken_lock)
        notetsleep(&netpoll_note, delay)
        unlock(&netpoll_stub_lock)
        osyield()
    }
    return (GList {}, 0)
}

function netpollinited() -> boolean {
    return netpoll_inited.load() != 0
}

function netpoll_any_waiters() -> boolean {
    return false
}

function netpoll_adjust_waiters(delta: int32) {
}
