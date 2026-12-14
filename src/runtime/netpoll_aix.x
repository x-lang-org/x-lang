// Copyright 2018 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/runtime/netpoll_aix.go
module runtime

import internal.runtime.atomic
import unsafe

let mutable libc_poll: LibFunc

//go:nosplit
function poll(pfds: &Pollfd, npfds: uintptr, timeout: uintptr) -> (int32, int32) {
    let (r, err) = syscall3(&libc_poll, pfds as unsafe::Pointer as uintptr, npfds, timeout)
    return (r as int32, err as int32)
}

// Pollfd represents the poll structure for AIX operating system.
struct Pollfd {
    fd: int32,
    events: int16,
    revents: int16,
}

const POLLIN = 0x0001

const POLLOUT = 0x0002

const POLLHUP = 0x2000

const POLLERR = 0x4000

let mutable pfds: [Pollfd]

let mutable pds: [&PollDesc]

let mutable mtxpoll: Mutex

let mutable mtxset: Mutex

let mutable rdwake: int32

let mutable wrwake: int32

//go:linkname pending_updates runtime.pendingUpdates
let mutable pending_updates: int32

//go:linkname netpoll_wake_sig runtime.netpollWakeSig
let mutable netpoll_wake_sig: atomic::Uint32

function netpollinit() {
    let (r, w, errno) = nonblocking_pipe()
    if errno != 0 {
        throw("netpollinit: failed to create pipe")
    }
    rdwake = r
    wrwake = w
    pfds = ([Pollfd])::with_length_and_capacity(1, 128)
    pfds[0].fd = rdwake
    pfds[0].events = POLLIN
    pds = ([&PollDesc])::with_length_and_capacity(1, 128)
    pds[0] = nil
}

//go:linkname netpoll_is_poll_descriptor runtime.netpollIsPollDescriptor
function netpoll_is_poll_descriptor(fd: uintptr) -> boolean {
    return fd == rdwake as uintptr or fd == wrwake as uintptr
}

// netpollwakeup writes on wrwake to wakeup poll before any changes.
function netpollwakeup() {
    if pending_updates == 0 {
        pending_updates = 1
        let mutable b = ([byte; 1]) { 0 }
        write(wrwake as uintptr, (&b[0]) as unsafe::Pointer, 1)
    }
}

function netpollopen(fd: uintptr, mutable pd: &PollDesc) -> int32 {
    lock(&mtxpoll)
    netpollwakeup()
    lock(&mtxset)
    unlock(&mtxpoll)
    pd.user = pfds.length() as uint32
    pfds = pfds.appending(Pollfd { fd: fd as int32 })
    pds = pds.appending(pd)
    unlock(&mtxset)
    return 0
}

function netpollclose(fd: uintptr) -> int32 {
    lock(&mtxpoll)
    netpollwakeup()
    lock(&mtxset)
    unlock(&mtxpoll)
    {
        let mutable i = 0
        while i < pfds.length() {
            if pfds[i].fd == fd as int32 {
                pfds[i] = pfds[pfds.length() - 1]
                pfds = pfds[..<pfds.length() - 1]
                pds[i] = pds[pds.length() - 1]
                pds[i].user = i as uint32
                pds = pds[..<pds.length() - 1]
                break
            }
            i += 1
        }
    }
    unlock(&mtxset)
    return 0
}

function netpollarm(pd: &PollDesc, mode: integer) {
    lock(&mtxpoll)
    netpollwakeup()
    lock(&mtxset)
    unlock(&mtxpoll)
    when mode is {
        'r' => {
            pfds[pd.user].events |= POLLIN
        }
        'w' => {
            pfds[pd.user].events |= POLLOUT
        }
    }
    unlock(&mtxset)
}

//go:linkname netpoll_break runtime.netpollBreak
// netpoll_break interrupts a poll.
function netpoll_break() {
    if not netpoll_wake_sig.compare_and_swap(0, 1) {
        return
    }
    let mutable b = ([byte; 1]) { 0 }
    write(wrwake as uintptr, (&b[0]) as unsafe::Pointer, 1)
}

// netpoll checks for ready network connections.
// Returns a list of tasks that become runnable,
// and a delta to add to netpollWaiters.
// This must never return an empty list with a non-zero delta.
// delay < 0: blocks indefinitely
// delay == 0: does not block, just polls
// delay > 0: block for up to that many nanoseconds
//go:nowritebarrierrec
function netpoll(delay: int64) -> (GList, int32) {
    let mutable timeout: uintptr = 0
    if delay < 0 {
        timeout = ~(0 as uintptr)
    } else if delay == 0 {
        return (GList {}, 0)
    } else if delay < 1e6 {
        timeout = 1
    } else if delay < 1e15 {
        timeout = (delay / 1e6) as uintptr
    } else {
        timeout = 1e9
    }
    label 'retry:
    lock(&mtxpoll)
    lock(&mtxset)
    pending_updates = 0
    unlock(&mtxpoll)
    let (mutable n, e) = poll(&pfds[0], pfds.length() as uintptr, timeout)
    if n < 0 {
        if e != EINTR {
            println("errno=", e, " len(pfds)=", pfds.length())
            throw("poll failed")
        }
        unlock(&mtxset)
        if timeout > 0 {
            return (GList {}, 0)
        }
        jump 'retry
    }
    if n != 0 and pfds[0].revents & (POLLIN | POLLHUP | POLLERR) != 0 {
        if delay != 0 {
            let mutable b: [byte; 1] = ([byte; 1])::zero()
            while read(rdwake, (&b[0]) as unsafe::Pointer, 1) == 1 {
            }
            netpoll_wake_sig.store(0)
        }
        n -= 1
    }
    let mutable to_run = GList {}
    let mutable delta = 0 as int32
    {
        let mutable i = 1
        while i < pfds.length() and n > 0 {
            let mutable pfd = &pfds[i]
            let mutable mode: int32 = 0
            if pfd.revents & (POLLIN | POLLHUP | POLLERR) != 0 {
                mode += 'r'
                pfd.events &= ~POLLIN
            }
            if pfd.revents & (POLLOUT | POLLHUP | POLLERR) != 0 {
                mode += 'w'
                pfd.events &= ~POLLOUT
            }
            if mode != 0 {
                pds[i].set_event_err(pfd.revents == POLLERR, 0)
                delta += netpollready(&to_run, pds[i], mode)
                n -= 1
            }
            i += 1
        }
    }
    unlock(&mtxset)
    return (to_run, delta)
}

//go:cgo_import_dynamic libc_poll poll "libc.a/shr_64.o"
//go:linkname libc_poll libc_poll
