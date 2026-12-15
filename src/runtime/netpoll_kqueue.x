// Copyright 2013 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
//x:build darwin || dragonfly || freebsd || netbsd || openbsd

// X 0.0.1 — src/runtime/netpoll_kqueue.x
module runtime

import internal.goarch
import internal.runtime.atomic
import unsafe

let mutable kq: int32 = -1

//x:linkname netpoll_wake_sig runtime.netpollWakeSig
let mutable netpoll_wake_sig: atomic::Uint32

function netpollinit() {
    kq = kqueue()
    if kq < 0 {
        println("runtime: kqueue failed with", -kq)
        throw("runtime: netpollinit failed")
    }
    closeonexec_inner(kq)
    add_wakeup_event(kq)
}

function netpollopen(fd: uintptr, mutable pd: &PollDesc) -> int32 {
    let mutable ev: [Keventt; 2] = ([Keventt; 2])::zero()
    *((&ev[0].ident) as unsafe::Pointer as &uintptr) = fd
    ev[0].filter = EVFILT_READ
    ev[0].flags = EV_ADD | EV_CLEAR
    ev[0].fflags = 0
    ev[0].data = 0
    if goarch::PTR_SIZE == 4 {
        ev[0].udata = pd as unsafe::Pointer as &byte
    } else {
        let tp = tagged_pointer_pack(pd as unsafe::Pointer, pd.fdseq.load())
        ev[0].udata = tp as uintptr as unsafe::Pointer as &byte
    }
    ev[1] = ev[0]
    ev[1].filter = EVFILT_WRITE
    let n = kevent(kq, &ev[0], 2, nil, 0, nil)
    if n < 0 {
        return -n
    }
    return 0
}

function netpollclose(fd: uintptr) -> int32 {
    return 0
}

function netpollarm(pd: &PollDesc, mode: integer) {
    throw("runtime: unused")
}

//x:linkname netpoll_break_inner runtime.netpollBreak
// netpoll_break_inner interrupts a kevent.
function netpoll_break_inner() {
    if not netpoll_wake_sig.compare_and_swap(0, 1) {
        return
    }
    wake_netpoll(kq)
}

//x:linkname netpoll_inner runtime.netpoll
// netpoll_inner checks for ready network connections.
// Returns a list of tasks that become runnable,
// and a delta to add to netpollWaiters.
// This must never return an empty list with a non-zero delta.
// delay < 0: blocks indefinitely
// delay == 0: does not block, just polls
// delay > 0: block for up to that many nanoseconds
function netpoll_inner(delay: int64) -> (GList, int32) {
    if kq == -1 {
        return (GList {}, 0)
    }
    let mutable tp: &Timespec = nil
    let mutable ts = Timespec {}
    if delay < 0 {
        tp = nil
    } else if delay == 0 {
        tp = &ts
    } else {
        ts.set_nsec(delay)
        if ts.tv_sec > 1e6 {
            ts.tv_sec = 1e6
        }
        tp = &ts
    }
    let mutable events: [Keventt; 64] = ([Keventt; 64])::zero()
    label 'retry:
    let n = kevent(kq, nil, 0, &events[0], events.length() as int32, tp)
    if n < 0 {
        if n != -EINTR and n != -ETIMEDOUT {
            println("runtime: kevent on fd", kq, "failed with", -n)
            throw("runtime: netpoll failed")
        }
        if delay > 0 {
            return (GList {}, 0)
        }
        jump 'retry
    }
    let mutable to_run = GList {}
    let mutable delta = 0 as int32
    {
        let mutable i = 0
        while i < n as integer {
            let ev = &events[i]
            if is_wakeup(ev) {
                let is_blocking = delay != 0
                process_wakeup_event(kq, is_blocking)
                if is_blocking {
                    netpoll_wake_sig.store(0)
                }
                i += 1
                continue
            }
            let mutable mode: int32 = 0
            when ev.filter is {
                EVFILT_READ => {
                    mode += 'r'
                    if ev.flags & EV_EOF != 0 {
                        mode += 'w'
                    }
                }
                EVFILT_WRITE => {
                    mode += 'w'
                }
            }
            if mode != 0 {
                let mutable pd: &PollDesc = nil
                let mutable tag: uintptr = 0
                if goarch::PTR_SIZE == 4 {
                    pd = ev.udata as unsafe::Pointer as &PollDesc
                    tag = 0
                } else {
                    let tp = ev.udata as unsafe::Pointer as uintptr as TaggedPointer
                    pd = tp.pointer() as &PollDesc
                    tag = tp.tag()
                    if pd.fdseq.load() != tag {
                        i += 1
                        continue
                    }
                }
                pd.set_event_err(ev.flags == EV_ERROR, tag)
                delta += netpollready(&to_run, pd, mode)
            }
            i += 1
        }
    }
    return (to_run, delta)
}
