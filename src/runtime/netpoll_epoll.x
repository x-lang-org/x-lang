// Copyright 2013 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
//x:build linux

// X 0.0.2 — src/runtime/netpoll_epoll.x
module runtime

import internal.runtime.atomic
import internal.runtime.syscall.linux
import unsafe

let mutable epfd: int32 = -1

//x:linkname netpoll_event_fd runtime.netpollEventFd
let mutable netpoll_event_fd: uintptr

//x:linkname netpoll_wake_sig runtime.netpollWakeSig
let mutable netpoll_wake_sig: atomic::Uint32

//x:linkname netpoll_pack_data runtime.netpollPackData
// netpoll_pack_data stores pd and its fdseq in the epoll data field of ev as
// a taggedPointer. A nil pd marks the netpollBreak eventfd: netpollopen always
// registers a non-nil *pollDesc, so netpollUnpackData can tell the two apart
// by the pointer alone, on any word size or endianness.
function netpoll_pack_data(mutable ev: &linux::EpollEvent, pd: &PollDesc, fdseq: uintptr) {
    *((&ev.data) as unsafe::Pointer as &TaggedPointer) = tagged_pointer_pack(pd as unsafe::Pointer, fdseq)
}

//x:linkname netpoll_unpack_data runtime.netpollUnpackData
// netpoll_unpack_data returns the pollDesc and fdseq stored by netpollPackData.
// pd is nil for the netpollBreak eventfd.
function netpoll_unpack_data(mutable ev: &linux::EpollEvent) -> (&PollDesc, uintptr) {
    let tp = *((&ev.data) as unsafe::Pointer as &TaggedPointer)
    return (tp.pointer() as &PollDesc, tp.tag())
}

function netpollinit() {
    let mutable errno: uintptr = 0
    (epfd, errno) = linux::epoll_create1(linux::EPOLL_CLOEXEC)
    if errno != 0 {
        println("runtime: epollcreate failed with", errno)
        throw("runtime: netpollinit failed")
    }
    let (efd, _re_0_1) = linux::eventfd(0, linux::EFD_CLOEXEC | linux::EFD_NONBLOCK)
    errno = _re_0_1
    if errno != 0 {
        println("runtime: eventfd failed with", errno)
        throw("runtime: eventfd failed")
    }
    let mutable ev = linux::EpollEvent { events: linux::EPOLLIN }
    netpoll_pack_data(&ev, nil, 0)
    errno = linux::epoll_ctl(epfd, linux::EPOLL_CTL_ADD, efd, &ev)
    if errno != 0 {
        println("runtime: epollctl failed with", errno)
        throw("runtime: epollctl failed")
    }
    netpoll_event_fd = efd as uintptr
}

//x:linkname netpoll_is_poll_descriptor runtime.netpollIsPollDescriptor
function netpoll_is_poll_descriptor(fd: uintptr) -> boolean {
    return fd == epfd as uintptr or fd == netpoll_event_fd
}

function netpollopen(fd: uintptr, mutable pd: &PollDesc) -> uintptr {
    let mutable ev = linux::EpollEvent {}
    ev.events = linux::EPOLLIN | linux::EPOLLOUT | linux::EPOLLRDHUP | linux::EPOLLET
    netpoll_pack_data(&ev, pd, pd.fdseq.load())
    return linux::epoll_ctl(epfd, linux::EPOLL_CTL_ADD, fd as int32, &ev)
}

function netpollclose(fd: uintptr) -> uintptr {
    let mutable ev = linux::EpollEvent {}
    return linux::epoll_ctl(epfd, linux::EPOLL_CTL_DEL, fd as int32, &ev)
}

function netpollarm(pd: &PollDesc, mode: integer) {
    throw("runtime: unused")
}

//x:linkname netpoll_break_inner runtime.netpollBreak
// netpoll_break_inner interrupts an epollwait.
function netpoll_break_inner() {
    if not netpoll_wake_sig.compare_and_swap(0, 1) {
        return
    }
    let mutable one: uint64 = 1
    let one_size = unsafe::sizeof(one) as int32
    loop {
        let n = write_inner(netpoll_event_fd, noescape((&one) as unsafe::Pointer), one_size)
        if n == one_size {
            break
        }
        if n == -EINTR {
            continue
        }
        if n == -EAGAIN {
            return
        }
        println("runtime: netpollBreak write failed with", -n)
        throw("runtime: netpollBreak write failed")
    }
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
    if epfd == -1 {
        return (GList {}, 0)
    }
    let mutable waitms: int32 = 0
    if delay < 0 {
        waitms = -1
    } else if delay == 0 {
        waitms = 0
    } else if delay < 1e6 {
        waitms = 1
    } else if delay < 1e15 {
        waitms = (delay / 1e6) as int32
    } else {
        waitms = 1e9
    }
    let events: [linux::EpollEvent; 128] = ([linux::EpollEvent; 128])::zero()
    label 'retry:
    let (n, errno) = linux::epoll_wait(epfd, events[..], events.length() as int32, waitms)
    if errno != 0 {
        if errno != EINTR {
            println("runtime: epollwait on fd", epfd, "failed with", errno)
            throw("runtime: netpoll failed")
        }
        if waitms > 0 {
            return (GList {}, 0)
        }
        jump 'retry
    }
    let mutable to_run = GList {}
    let mutable delta = 0 as int32
    {
        let mutable i = 0 as int32
        while i < n {
            let mutable ev = events[i]
            if ev.events == 0 {
                i += 1
                continue
            }
            let (mutable pd, tag) = netpoll_unpack_data(&ev)
            if pd == nil {
                if ev.events != linux::EPOLLIN {
                    println("runtime: netpoll: eventfd ready for", ev.events)
                    throw("runtime: netpoll: eventfd ready for something unexpected")
                }
                if delay != 0 {
                    let mutable one: uint64 = 0
                    read_inner(netpoll_event_fd as int32, noescape((&one) as unsafe::Pointer), unsafe::sizeof(one) as int32)
                    netpoll_wake_sig.store(0)
                }
                i += 1
                continue
            }
            let mutable mode: int32 = 0
            if ev.events & (linux::EPOLLIN | linux::EPOLLRDHUP | linux::EPOLLHUP | linux::EPOLLERR) != 0 {
                mode += 'r'
            }
            if ev.events & (linux::EPOLLOUT | linux::EPOLLHUP | linux::EPOLLERR) != 0 {
                mode += 'w'
            }
            if mode != 0 {
                if pd.fdseq.load() == tag {
                    pd.set_event_err(ev.events == linux::EPOLLERR, tag)
                    delta += netpollready(&to_run, pd, mode)
                }
            }
            i += 1
        }
    }
    return (to_run, delta)
}
