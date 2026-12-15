// Copyright 2024 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
//x:build darwin || dragonfly || freebsd

// X 0.0.3 — src/runtime/netpoll_kqueue_event.x
module runtime

import unsafe as _

// Magic number of identifier used for EVFILT_USER.
// This number had zero Google results when it's created.
// That way, people will be directed here when this number
// get printed somehow and they search for it.
const KQ_IDENT = 0xee1eb9f4

//x:linkname add_wakeup_event runtime.addWakeupEvent
function add_wakeup_event(kq: int32) {
    let mutable ev = Keventt { ident: KQ_IDENT, filter: EVFILT_USER, flags: EV_ADD | EV_CLEAR }
    loop {
        let n = kevent(kq, &ev, 1, nil, 0, nil)
        if n == 0 {
            break
        }
        if n == -EINTR {
            continue
        }
        println("runtime: kevent for EVFILT_USER failed with", -n)
        throw("runtime: kevent failed")
    }
}

//x:linkname wake_netpoll runtime.wakeNetpoll
function wake_netpoll(kq: int32) {
    let mutable ev = Keventt { ident: KQ_IDENT, filter: EVFILT_USER, fflags: NOTE_TRIGGER }
    loop {
        let n = kevent(kq, &ev, 1, nil, 0, nil)
        if n == 0 {
            break
        }
        if n == -EINTR {
            continue
        }
        println("runtime: netpollBreak write failed with", -n)
        throw("runtime: netpollBreak write failed")
    }
}

//x:linkname is_wakeup runtime.isWakeup
function is_wakeup(ev: &Keventt) -> boolean {
    if ev.filter == EVFILT_USER {
        if ev.ident == KQ_IDENT {
            return true
        }
        println("runtime: netpoll: break fd ready for", ev.ident)
        throw("runtime: netpoll: break fd ready for something unexpected")
    }
    return false
}

//x:linkname process_wakeup_event runtime.processWakeupEvent
function process_wakeup_event(kq: int32, is_blocking: boolean) {
    if not is_blocking {
        wake_netpoll(kq)
    }
}

//x:linkname netpoll_is_poll_descriptor runtime.netpollIsPollDescriptor
function netpoll_is_poll_descriptor(fd: uintptr) -> boolean {
    return fd == kq as uintptr
}
