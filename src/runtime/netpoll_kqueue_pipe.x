// Copyright 2024 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
//go:build netbsd || openbsd

// Translated from go1.27.5 src/runtime/netpoll_kqueue_pipe.go
module runtime

import unsafe

let mutable netpoll_break_rd: uintptr = 0

let mutable netpoll_break_wr: uintptr = 0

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

function process_wakeup_event(_: int32, is_blocking: boolean) {
    if not is_blocking {
        return
    }
    let mutable buf: [byte; 16] = ([byte; 16])::zero()
    read(netpoll_break_rd as int32, noescape((&buf[0]) as unsafe::Pointer), buf.length() as int32)
}

function netpoll_is_poll_descriptor(fd: uintptr) -> boolean {
    return fd == kq as uintptr or fd == netpoll_break_rd or fd == netpoll_break_wr
}
