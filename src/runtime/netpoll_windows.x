// Copyright 2013 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.1 — src/runtime/netpoll_windows.x
module runtime

import internal.goarch
import internal.runtime.atomic
import internal.runtime.syscall.windows
import unsafe

const NETPOLL_SOURCE_READY = 1

const NETPOLL_SOURCE_BREAK = 2

const NETPOLL_SOURCE_TIMER = 3

// SOURCE_BITS is the number of bits needed to represent a source.
// 4 bits can hold 16 different sources, which is more than enough.
// It is set to a low value so the overlapped entry key can
// contain as much bits as possible for the pollDesc pointer.
const SOURCE_BITS = 4

const SOURCE_MASKS = (1 << SOURCE_BITS) - 1

//x:linkname pack_netpoll_key runtime.packNetpollKey
// pack_netpoll_key creates a key from a source and a tag.
// Bits that don't fit in the result are discarded.
function pack_netpoll_key(source: uint8, pd: &PollDesc) -> uintptr {
    if source > (1 << SOURCE_BITS) - 1 {
        throw("runtime: source value is too large")
    }
    if goarch::PTR_SIZE == 4 {
        return ((pd as unsafe::Pointer as uintptr) << SOURCE_BITS) | (source as uintptr)
    }
    return tagged_pointer_pack(pd as unsafe::Pointer, source as uintptr) as uintptr
}

//x:linkname unpack_netpoll_source runtime.unpackNetpollSource
// unpack_netpoll_source returns the source packed key.
function unpack_netpoll_source(key: uintptr) -> uint8 {
    if goarch::PTR_SIZE == 4 {
        return (key & SOURCE_MASKS) as uint8
    }
    return (key as TaggedPointer).tag() as uint8
}

// PollOperation must be the same as beginning of internal/poll.operation.
// Keep these in sync.
struct PollOperation {
    _: windows::Overlapped,
    pd: &PollDesc,
    mode: int32,
}

//x:linkname poll_operation_from_overlapped_entry runtime.pollOperationFromOverlappedEntry
// poll_operation_from_overlapped_entry returns the pollOperation contained in
// e. It can return nil if the entry is not from internal/poll.
// See go.dev/issue/58870
function poll_operation_from_overlapped_entry(e: &OverlappedEntry) -> &PollOperation {
    if e.ov == nil {
        return nil
    }
    let op = e.ov as unsafe::Pointer as &PollOperation
    let mutable key_match: boolean = false
    if goarch::PTR_SIZE == 4 {
        key_match = e.key & ~(SOURCE_MASKS as uintptr) == (op.pd as unsafe::Pointer as uintptr) << SOURCE_BITS
    } else {
        key_match = (e.key as TaggedPointer).pointer() as &PollDesc == op.pd
    }
    if not key_match {
        return nil
    }
    return op
}

// OverlappedEntry contains the information returned by a call to GetQueuedCompletionStatusEx.
// https://learn.microsoft.com/en-us/windows/win32/api/minwinbase/ns-minwinbase-overlapped_entry
struct OverlappedEntry {
    key: uintptr,
    ov: &windows::Overlapped,
    internal: uintptr,
    qty: uint32,
}

let mutable iocphandle: uintptr = windows::INVALID_HANDLE_VALUE

//x:linkname netpoll_wake_sig runtime.netpollWakeSig
let mutable netpoll_wake_sig: atomic::Uint32

function netpollinit() {
    iocphandle = stdcall(create_io_completion_port, windows::INVALID_HANDLE_VALUE, 0, 0, windows::DWORD_MAX)
    if iocphandle == 0 {
        println("runtime: CreateIoCompletionPort failed (errno=", getlasterror(), ")")
        throw("runtime: netpollinit failed")
    }
}

//x:linkname netpoll_is_poll_descriptor runtime.netpollIsPollDescriptor
function netpoll_is_poll_descriptor(fd: uintptr) -> boolean {
    return fd == iocphandle
}

function netpollopen(fd: uintptr, pd: &PollDesc) -> int32 {
    let key = pack_netpoll_key(NETPOLL_SOURCE_READY, pd)
    if stdcall(create_io_completion_port, fd, iocphandle, key, 0) == 0 {
        return getlasterror() as int32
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
function netpoll_break_inner() {
    if not netpoll_wake_sig.compare_and_swap(0, 1) {
        return
    }
    let key = pack_netpoll_key(NETPOLL_SOURCE_BREAK, nil)
    if stdcall(post_queued_completion_status, iocphandle, 0, key, 0) == 0 {
        println("runtime: netpoll: PostQueuedCompletionStatus failed (errno=", getlasterror(), ")")
        throw("runtime: netpoll: PostQueuedCompletionStatus failed")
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
function netpoll_inner(mutable delay: int64) -> (GList, int32) {
    if iocphandle == windows::INVALID_HANDLE_VALUE {
        return (GList {}, 0)
    }
    let mutable entries: [OverlappedEntry; 64] = ([OverlappedEntry; 64])::zero()
    let mutable wait: uint32 = 0
    let mutable to_run = GList {}
    let mutable mp = getg_inner().m
    if delay >= 1e15 {
        delay = 1e15
    }
    if delay > 0 and mp.m_os.wait_iocp_handle != 0 {
        let signaled = netpoll_queue_timer(delay)
        if signaled {
            return (GList {}, 0)
        }
    }
    if delay < 0 {
        wait = windows::INFINITE
    } else if delay == 0 {
        wait = 0
    } else if delay < 1e6 {
        wait = 1
    } else {
        wait = (delay / 1e6) as uint32
    }
    let mutable n = entries.length() / (gomaxprocs_inner as integer)
    if n < 8 {
        n = 8
    }
    if delay != 0 {
        mp.blocked = true
    }
    if stdcall(get_queued_completion_status_ex, iocphandle, (&entries[0]) as unsafe::Pointer as uintptr, n as uintptr, (&n) as unsafe::Pointer as uintptr, wait as uintptr, 0) == 0 {
        mp.blocked = false
        let errno = getlasterror()
        if errno == windows::WAIT_TIMEOUT {
            return (GList {}, 0)
        }
        println("runtime: GetQueuedCompletionStatusEx failed (errno=", errno, ")")
        throw("runtime: netpoll failed")
    }
    mp.blocked = false
    let mutable delta = 0 as int32
    {
        let mutable i = 0
        while i < n {
            let e = &entries[i]
            when unpack_netpoll_source(e.key) is {
                NETPOLL_SOURCE_READY => {
                    let op = poll_operation_from_overlapped_entry(e)
                    if op == nil {
                        i += 1
                        continue
                    }
                    let mode = op.mode
                    if mode != 'r' and mode != 'w' {
                        println("runtime: GetQueuedCompletionStatusEx returned net_op with invalid mode=", mode)
                        throw("runtime: netpoll failed")
                    }
                    delta += netpollready(&to_run, op.pd, mode)
                }
                NETPOLL_SOURCE_BREAK => {
                    netpoll_wake_sig.store(0)
                    if delay == 0 {
                        netpoll_break_inner()
                    }
                }
                NETPOLL_SOURCE_TIMER => {
                }
                _ => {
                    println("runtime: GetQueuedCompletionStatusEx returned net_op with invalid key=", e.key)
                    throw("runtime: netpoll failed")
                }
            }
            i += 1
        }
    }
    return (to_run, delta)
}

//x:linkname netpoll_queue_timer runtime.netpollQueueTimer
// netpoll_queue_timer queues a timer to wake up the poller after the given delay.
// It returns true if the timer expired during this call.
function netpoll_queue_timer(delay: int64) -> boolean {
    let mutable signaled: boolean = false
    let mp = getg_inner().m
    let errno = stdcall(nt_cancel_wait_completion_packet, mp.m_os.wait_iocp_handle, 1)
    when errno is {
        windows::STATUS_CANCELLED => {
            let mutable dt = -delay / 100
            if stdcall(set_waitable_timer, mp.m_os.wait_iocp_timer, (&dt) as unsafe::Pointer as uintptr, 0, 0, 0, 0) == 0 {
                println("runtime: SetWaitableTimer failed; errno=", getlasterror())
                throw("runtime: netpoll failed")
            }
            let key = pack_netpoll_key(NETPOLL_SOURCE_TIMER, nil)
            {
                let errno = stdcall(nt_associate_wait_completion_packet, mp.m_os.wait_iocp_handle, iocphandle, mp.m_os.wait_iocp_timer, key, 0, 0, 0, (&signaled) as unsafe::Pointer as uintptr)
                if errno != 0 {
                    println("runtime: NtAssociateWaitCompletionPacket failed; errno=", errno)
                    throw("runtime: netpoll failed")
                }
            }
        }
        windows::STATUS_SUCCESS => {
            let mutable dt = -delay / 100
            if stdcall(set_waitable_timer, mp.m_os.wait_iocp_timer, (&dt) as unsafe::Pointer as uintptr, 0, 0, 0, 0) == 0 {
                println("runtime: SetWaitableTimer failed; errno=", getlasterror())
                throw("runtime: netpoll failed")
            }
            let key = pack_netpoll_key(NETPOLL_SOURCE_TIMER, nil)
            {
                let errno = stdcall(nt_associate_wait_completion_packet, mp.m_os.wait_iocp_handle, iocphandle, mp.m_os.wait_iocp_timer, key, 0, 0, 0, (&signaled) as unsafe::Pointer as uintptr)
                if errno != 0 {
                    println("runtime: NtAssociateWaitCompletionPacket failed; errno=", errno)
                    throw("runtime: netpoll failed")
                }
            }
        }
        windows::STATUS_PENDING => {
        }
        _ => {
            println("runtime: NtCancelWaitCompletionPacket failed; errno=", errno)
            throw("runtime: netpoll failed")
        }
    }
    return signaled
}
