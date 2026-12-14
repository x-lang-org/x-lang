// Copyright 2024 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
//go:build netbsd || openbsd

// Translated from go1.27.5 src/runtime/netpoll_kqueue_pipe.go
module runtime

import unsafe

//go:linkname netpoll_break_rd runtime.netpollBreakRd
let mutable netpoll_break_rd: uintptr

//go:linkname netpoll_break_wr runtime.netpollBreakWr
let mutable netpoll_break_wr: uintptr

//go:linkname add_wakeup_event runtime.addWakeupEvent
function add_wakeup_event(kq: int32) {
    let (r, w, errno) = nonblocking_pipe()
    if errno != 0 {
        println("runtime: pipe failed with", -errno)
        throw("runtime: pipe failed")
    }
    let mutable ev = Keventt { filter: EVFILT_READ, flags: EV_ADD }
    *((&ev.ident) as unsafe::Pointer as &uintptr) = r as uintptr
    let n = kevent(kq, &ev, 1, nil, 0, nil)
    if n < 0 {
        println("runtime: kevent failed with", -n)
        throw("runtime: kevent failed")
    }
    netpoll_break_rd = r as uintptr
    netpoll_break_wr = w as uintptr
}

//go:linkname wake_netpoll runtime.wakeNetpoll
function wake_netpoll(_: int32) {
    loop {
        let mutable b: byte = 0
        let n = write(netpoll_break_wr, (&b) as unsafe::Pointer, 1)
        if n == 1 or n == -EAGAIN {
            break
        }
        if n == -EINTR {
            continue
        }
        println("runtime: netpollBreak write failed with", -n)
        throw("runtime: netpollBreak write failed")
    }
}

//go:linkname is_wakeup runtime.isWakeup
function is_wakeup(ev: &Keventt) -> boolean {
    if ev.ident as uintptr == netpoll_break_rd {
        if ev.filter == EVFILT_READ {
            return true
        }
        println("runtime: netpoll: break fd ready for", ev.filter)
        throw("runtime: netpoll: break fd ready for something unexpected")
    }
    return false
}

//go:linkname process_wakeup_event runtime.processWakeupEvent
function process_wakeup_event(_: int32, is_blocking: boolean) {
    if not is_blocking {
        return
    }
    let mutable buf: [byte; 16] = ([byte; 16])::zero()
    read(netpoll_break_rd as int32, noescape((&buf[0]) as unsafe::Pointer), buf.length() as int32)
}

//go:linkname netpoll_is_poll_descriptor runtime.netpollIsPollDescriptor
function netpoll_is_poll_descriptor(fd: uintptr) -> boolean {
    return fd == kq as uintptr or fd == netpoll_break_rd or fd == netpoll_break_wr
}
