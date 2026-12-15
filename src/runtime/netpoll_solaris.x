// Copyright 2014 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.1 — src/runtime/netpoll_solaris.x
module runtime

import internal.goarch
import internal.runtime.atomic
import unsafe

let mutable libc_port_create: LibcFunc

let mutable libc_port_associate: LibcFunc

let mutable libc_port_dissociate: LibcFunc

let mutable libc_port_getn: LibcFunc

let mutable libc_port_alert: LibcFunc

//x:linkname netpoll_wake_sig runtime.netpollWakeSig
let mutable netpoll_wake_sig: atomic::Uint32

function errno() -> int32 {
    return *getg_inner().m.m_os.perrno
}

function port_create() -> int32 {
    return sysvicall0(&libc_port_create) as int32
}

function port_associate(port: int32, source: int32, object: uintptr, events: uint32, user: uintptr) -> int32 {
    return sysvicall5(&libc_port_associate, port as uintptr, source as uintptr, object, events as uintptr, user) as int32
}

function port_dissociate(port: int32, source: int32, object: uintptr) -> int32 {
    return sysvicall3(&libc_port_dissociate, port as uintptr, source as uintptr, object) as int32
}

function port_getn(port: int32, evs: &Portevent, max: uint32, nget: &uint32, timeout: &Timespec) -> int32 {
    return sysvicall5(&libc_port_getn, port as uintptr, evs as unsafe::Pointer as uintptr, max as uintptr, nget as unsafe::Pointer as uintptr, timeout as unsafe::Pointer as uintptr) as int32
}

function port_alert(port: int32, flags: uint32, events: uint32, user: uintptr) -> int32 {
    return sysvicall4(&libc_port_alert, port as uintptr, flags as uintptr, events as uintptr, user) as int32
}

let mutable portfd: int32 = -1

function netpollinit() {
    portfd = port_create()
    if portfd >= 0 {
        closeonexec_inner(portfd)
        return
    }
    print("runtime: port_create failed (errno=", errno(), ")\n")
    throw("runtime: netpollinit failed")
}

//x:linkname netpoll_is_poll_descriptor runtime.netpollIsPollDescriptor
function netpoll_is_poll_descriptor(fd: uintptr) -> boolean {
    return fd == portfd as uintptr
}

function netpollopen(fd: uintptr, mutable pd: &PollDesc) -> int32 {
    lock_inner(&pd.lock)
    pd.user = 0
    let tp = tagged_pointer_pack(pd as unsafe::Pointer, pd.fdseq.load())
    if goarch::PTR_SIZE != 8 {
        throw("runtime: netpollopen: unsupported pointer size")
    }
    let r = port_associate(portfd, PORT_SOURCE_FD, fd, 0, tp as uintptr)
    unlock_inner(&pd.lock)
    return r
}

function netpollclose(fd: uintptr) -> int32 {
    return port_dissociate(portfd, PORT_SOURCE_FD, fd)
}

// Updates the association with a new set of interested events. After
// this call, port_getn will return one and only one event for that
// particular descriptor, so this function needs to be called again.
function netpollupdate(mutable pd: &PollDesc, set: uint32, clear: uint32) {
    if pd.info().closing() {
        return
    }
    let old = pd.user
    let events = (old & ~clear) | set
    if old == events {
        return
    }
    let tp = tagged_pointer_pack(pd as unsafe::Pointer, pd.fdseq.load())
    if events != 0 and port_associate(portfd, PORT_SOURCE_FD, pd.fd, events, tp as uintptr) != 0 {
        print("runtime: port_associate failed (errno=", errno(), ")\n")
        throw("runtime: netpollupdate failed")
    }
    pd.user = events
}

// subscribe the fd to the port such that port_getn will return one event.
function netpollarm(mutable pd: &PollDesc, mode: integer) {
    lock_inner(&pd.lock)
    when mode is {
        'r' => {
            netpollupdate(pd, POLLIN, 0)
        }
        'w' => {
            netpollupdate(pd, POLLOUT, 0)
        }
        _ => {
            throw("runtime: bad mode")
        }
    }
    unlock_inner(&pd.lock)
}

//x:linkname netpoll_break_inner runtime.netpollBreak
// netpoll_break_inner interrupts a port_getn wait.
function netpoll_break_inner() {
    if not netpoll_wake_sig.compare_and_swap(0, 1) {
        return
    }
    if port_alert(portfd, PORT_ALERT_UPDATE, POLLHUP, (&portfd) as unsafe::Pointer as uintptr) < 0 {
        {
            let e = errno()
            if e != EBUSY {
                println("runtime: port_alert failed with", e)
                throw("runtime: netpoll: port_alert failed")
            }
        }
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
    if portfd == -1 {
        return (GList {}, 0)
    }
    let mutable wait: &Timespec = nil
    let mutable ts = Timespec {}
    if delay < 0 {
        wait = nil
    } else if delay == 0 {
        wait = &ts
    } else {
        ts.set_nsec(delay)
        if ts.tv_sec > 1e6 {
            ts.tv_sec = 1e6
        }
        wait = &ts
    }
    let mutable events: [Portevent; 128] = ([Portevent; 128])::zero()
    label 'retry:
    let mutable n: uint32 = 1
    let mutable r = port_getn(portfd, &events[0], events.length() as uint32, &n, wait)
    let e = errno()
    if r < 0 and e == ETIME and n > 0 {
        r = 0
    }
    if r < 0 {
        if e != EINTR and e != ETIME {
            print("runtime: port_getn on fd ", portfd, " failed (errno=", e, ")\n")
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
            if ev.portev_source == PORT_SOURCE_ALERT {
                if ev.portev_events != POLLHUP or ev.portev_user as unsafe::Pointer != (&portfd) as unsafe::Pointer {
                    throw("runtime: netpoll: bad port_alert wakeup")
                }
                if delay != 0 {
                    if port_alert(portfd, 0, 0, 0) < 0 {
                        let e = errno()
                        println("runtime: port_alert failed with", e)
                        throw("runtime: netpoll: port_alert failed")
                    }
                    netpoll_wake_sig.store(0)
                }
                i += 1
                continue
            }
            if ev.portev_events == 0 {
                i += 1
                continue
            }
            let tp = ev.portev_user as unsafe::Pointer as uintptr as TaggedPointer
            let mutable pd = tp.pointer() as &PollDesc
            if pd.fdseq.load() != tp.tag() {
                i += 1
                continue
            }
            let mutable mode: int32 = 0
            let mutable clear: int32 = 0
            if ev.portev_events & (POLLIN | POLLHUP | POLLERR) != 0 {
                mode += 'r'
                clear |= POLLIN
            }
            if ev.portev_events & (POLLOUT | POLLHUP | POLLERR) != 0 {
                mode += 'w'
                clear |= POLLOUT
            }
            if clear != 0 {
                lock_inner(&pd.lock)
                netpollupdate(pd, 0, clear as uint32)
                unlock_inner(&pd.lock)
            }
            if mode != 0 {
                delta += netpollready(&to_run, pd, mode)
            }
            i += 1
        }
    }
    return (to_run, delta)
}

//x:cgo_import_dynamic libc_port_create port_create "libc.so"
//x:cgo_import_dynamic libc_port_associate port_associate "libc.so"
//x:cgo_import_dynamic libc_port_dissociate port_dissociate "libc.so"
//x:cgo_import_dynamic libc_port_getn port_getn "libc.so"
//x:cgo_import_dynamic libc_port_alert port_alert "libc.so"
//x:linkname libc_port_create libc_port_create
//x:linkname libc_port_associate libc_port_associate
//x:linkname libc_port_dissociate libc_port_dissociate
//x:linkname libc_port_getn libc_port_getn
//x:linkname libc_port_alert libc_port_alert
