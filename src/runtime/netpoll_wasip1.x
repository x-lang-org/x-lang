// Copyright 2023 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
//x:build wasip1

// X 0.0.3 — src/runtime/netpoll_wasip1.x
module runtime

import unsafe

const EINTR = 27

let mutable evts: [Event]

let mutable subs: [Subscription]

let mutable pds: [&PollDesc]

let mutable mtx: Mutex_inner

function netpollinit() {
    subs = ([Subscription])::with_length_and_capacity(1, 128)
    evts = ([Event])::with_capacity(128)
    pds = ([&PollDesc])::with_capacity(128)
    let mutable timeout = &subs[0]
    let mutable eventtype = timeout.u.eventtype()
    *eventtype = EVENTTYPE_CLOCK
    let mutable clock = timeout.u.subscription_clock()
    clock.id = CLOCK_MONOTONIC
    clock.precision = 1e3
}

//x:linkname netpoll_is_poll_descriptor runtime.netpollIsPollDescriptor
function netpoll_is_poll_descriptor(fd: uintptr) -> boolean {
    return false
}

function netpollopen(fd: uintptr, mutable pd: &PollDesc) -> int32 {
    lock_inner(&mtx)
    pds = pds.appending(pd)
    pd.user = ((DISARMED as uint32) << 16) | (DISARMED as uint32)
    unlock_inner(&mtx)
    return 0
}

const DISARMED = 0xFFFF

function netpollarm(mutable pd: &PollDesc, mode: integer) {
    lock_inner(&mtx)
    let mutable s = Subscription {}
    s.userdata = pd as unsafe::Pointer as uintptr as Userdata
    let mutable fd_readwrite = s.u.subscription_fd_readwrite()
    fd_readwrite.fd = pd.fd as int32
    let mutable ridx = (pd.user >> 16) as integer
    let mutable widx = (pd.user & 0xFFFF) as integer
    if (mode == 'r' and ridx != DISARMED) or (mode == 'w' and widx != DISARMED) {
        unlock_inner(&mtx)
        return
    }
    let mutable eventtype = s.u.eventtype()
    when mode is {
        'r' => {
            *eventtype = EVENTTYPE_FD_READ
            ridx = subs.length()
        }
        'w' => {
            *eventtype = EVENTTYPE_FD_WRITE
            widx = subs.length()
        }
    }
    if subs.length() == DISARMED {
        throw("overflow")
    }
    pd.user = ((ridx as uint32) << 16) | (widx as uint32)
    subs = subs.appending(s)
    evts = evts.appending(Event {})
    unlock_inner(&mtx)
}

function netpolldisarm(pd: &PollDesc, mode: int32) {
    when mode is {
        'r' => {
            removesub((pd.user >> 16) as integer)
        }
        'w' => {
            removesub((pd.user & 0xFFFF) as integer)
        }
        'r' + 'w' => {
            removesub((pd.user >> 16) as integer)
            removesub((pd.user & 0xFFFF) as integer)
        }
    }
}

function removesub(i: integer) {
    if i == DISARMED {
        return
    }
    let j = subs.length() - 1
    let pdi = subs[i].userdata as uintptr as unsafe::Pointer as &PollDesc
    let pdj = subs[j].userdata as uintptr as unsafe::Pointer as &PollDesc
    swapsub(pdi, i, DISARMED)
    swapsub(pdj, j, i)
    subs = subs[..<j]
}

function swapsub(mutable pd: &PollDesc, from: integer, to: integer) {
    if from == to {
        return
    }
    let mutable ridx = (pd.user >> 16) as integer
    let mutable widx = (pd.user & 0xFFFF) as integer
    if ridx == from {
        ridx = to
    } else if widx == from {
        widx = to
    }
    pd.user = ((ridx as uint32) << 16) | (widx as uint32)
    if to != DISARMED {
        (subs[to], subs[from]) = (subs[from], subs[to])
    }
}

function netpollclose(fd: uintptr) -> int32 {
    lock_inner(&mtx)
    {
        let mutable i = 0
        while i < pds.length() {
            if pds[i].fd == fd {
                netpolldisarm(pds[i], 'r' + 'w')
                pds[i] = pds[pds.length() - 1]
                pds = pds[..<pds.length() - 1]
                break
            }
            i += 1
        }
    }
    unlock_inner(&mtx)
    return 0
}

//x:linkname netpoll_break_inner runtime.netpollBreak
function netpoll_break_inner() {
}

//x:linkname netpoll_inner runtime.netpoll
function netpoll_inner(delay: int64) -> (GList, int32) {
    lock_inner(&mtx)
    let mutable pollsubs = subs
    if delay >= 0 {
        let mutable timeout = &subs[0]
        let mutable clock = timeout.u.subscription_clock()
        clock.timeout = delay as uint64
    } else {
        pollsubs = subs[1..]
    }
    if pollsubs.length() == 0 {
        unlock_inner(&mtx)
        return (GList {}, 0)
    }
    evts = evts[..<pollsubs.length()]
    evts.clear()
    label 'retry:
    let mutable nevents: Size = 0
    let errno = poll_oneoff(&pollsubs[0], &evts[0], pollsubs.length() as uint32, &nevents)
    if errno != 0 {
        if errno != EINTR {
            println("errno=", errno, " len(pollsubs)=", pollsubs.length())
            throw("poll_oneoff failed")
        }
        if delay > 0 {
            unlock_inner(&mtx)
            return (GList {}, 0)
        }
        jump 'retry
    }
    let mutable to_run = GList {}
    let mutable delta = 0 as int32
    {
        let mutable i = 0
        while i < nevents as integer {
            let e = &evts[i]
            if e.typ == EVENTTYPE_CLOCK {
                i += 1
                continue
            }
            let hangup = e.fd_readwrite.flags & FD_READWRITE_HANGUP != 0
            let mutable mode: int32 = 0
            if e.typ == EVENTTYPE_FD_READ or e.error != 0 or hangup {
                mode += 'r'
            }
            if e.typ == EVENTTYPE_FD_WRITE or e.error != 0 or hangup {
                mode += 'w'
            }
            if mode != 0 {
                let mutable pd = e.userdata as uintptr as unsafe::Pointer as &PollDesc
                netpolldisarm(pd, mode)
                pd.set_event_err(e.error != 0, 0)
                delta += netpollready(&to_run, pd, mode)
            }
            i += 1
        }
    }
    unlock_inner(&mtx)
    return (to_run, delta)
}
