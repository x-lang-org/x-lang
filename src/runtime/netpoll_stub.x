// Copyright 2013 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
//x:build plan9

// X 0.0.1 — src/runtime/netpoll_stub.x
module runtime

import internal.runtime.atomic
import unsafe as _

//x:linkname netpoll_inited runtime.netpollInited
let mutable netpoll_inited: atomic::Uint32

//x:linkname netpoll_stub_lock runtime.netpollStubLock
let mutable netpoll_stub_lock: Mutex_inner

//x:linkname netpoll_note runtime.netpollNote
let mutable netpoll_note: Note

//x:linkname netpoll_broken_lock runtime.netpollBrokenLock
// netpollBroken, protected by netpollBrokenLock, avoids a double notewakeup.
let mutable netpoll_broken_lock: Mutex_inner

//x:linkname netpoll_broken runtime.netpollBroken
let mutable netpoll_broken: boolean

//x:linkname netpoll_generic_init_inner runtime.netpollGenericInit
function netpoll_generic_init_inner() {
    netpoll_inited.store(1)
}

//x:linkname netpoll_break_inner runtime.netpollBreak
function netpoll_break_inner() {
    lock_inner(&netpoll_broken_lock)
    let broken = netpoll_broken
    netpoll_broken = true
    if not broken {
        notewakeup(&netpoll_note)
    }
    unlock_inner(&netpoll_broken_lock)
}

//x:linkname netpoll_inner runtime.netpoll
// Polls for ready network connections.
// Returns a list of tasks that become runnable,
// and a delta to add to netpollWaiters.
// This must never return an empty list with a non-zero delta.
function netpoll_inner(delay: int64) -> (GList, int32) {
    if delay != 0 {
        lock_inner(&netpoll_stub_lock)
        lock_inner(&netpoll_broken_lock)
        noteclear(&netpoll_note)
        netpoll_broken = false
        unlock_inner(&netpoll_broken_lock)
        notetsleep(&netpoll_note, delay)
        unlock_inner(&netpoll_stub_lock)
        osyield()
    }
    return (GList {}, 0)
}

function netpollinited() -> boolean {
    return netpoll_inited.load() != 0
}

//x:linkname netpoll_any_waiters runtime.netpollAnyWaiters
function netpoll_any_waiters() -> boolean {
    return false
}

//x:linkname netpoll_adjust_waiters runtime.netpollAdjustWaiters
function netpoll_adjust_waiters(delta: int32) {
}
