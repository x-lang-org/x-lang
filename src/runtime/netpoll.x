// Copyright 2013 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
//x:build unix || (js && wasm) || wasip1 || windows

// X 0.0.2 — src/runtime/netpoll.x
module runtime

import internal.runtime.atomic
import internal.runtime.sys
import unsafe

const POLL_NO_ERROR = 0

const POLL_ERR_CLOSING = 1

const POLL_ERR_TIMEOUT = 2

const POLL_ERR_NOT_POLLABLE = 3

const PD_NIL: uintptr = 0

const PD_READY: uintptr = 1

const PD_WAIT: uintptr = 2

const POLL_BLOCK_SIZE = 4 * 1024

// Network poller descriptor.
// No heap pointers.
struct PollDesc {
    _: sys::NotInHeap,
    link: &PollDesc,
    fd: uintptr,
    fdseq: atomic::Uintptr,
    atomic_info: atomic::Uint32,
    rg: atomic::Uintptr,
    wg: atomic::Uintptr,
    lock: Mutex_inner,
    closing: boolean,
    rrun: boolean,
    wrun: boolean,
    user: uint32,
    rseq: uintptr,
    rt: Timer,
    rd: int64,
    wseq: uintptr,
    wt: Timer,
    wd: int64,
    self: &PollDesc,
}

// PollInfo is the bits needed by netpollcheckerr, stored atomically,
// mostly duplicating state that is manipulated under lock in pollDesc.
// The one exception is the pollEventErr bit, which is maintained only
// in the pollInfo.
type PollInfo = uint32

const POLL_CLOSING = 1

const POLL_EVENT_ERR = 2

const POLL_EXPIRED_READ_DEADLINE = 4

const POLL_EXPIRED_WRITE_DEADLINE = 8

const POLL_FD_SEQ = 16

const POLL_FD_SEQ_BITS = 20

const POLL_FD_SEQ_MASK = (1 << POLL_FD_SEQ_BITS) - 1

function (i: PollInfo).closing() -> boolean {
    return i & POLL_CLOSING != 0
}

function (i: PollInfo).event_err() -> boolean {
    return i & POLL_EVENT_ERR != 0
}

function (i: PollInfo).expired_read_deadline() -> boolean {
    return i & POLL_EXPIRED_READ_DEADLINE != 0
}

function (i: PollInfo).expired_write_deadline() -> boolean {
    return i & POLL_EXPIRED_WRITE_DEADLINE != 0
}

// PollDesc.info returns the pollInfo corresponding to pd.
function (mutable pd: &PollDesc).info() -> PollInfo {
    return pd.atomic_info.load() as PollInfo
}

// PollDesc.publish_info updates pd.atomicInfo (returned by pd.info)
// using the other values in pd.
// It must be called while holding pd.lock,
// and it must be called after changing anything
// that might affect the info bits.
// In practice this means after changing closing
// or changing rd or wd from < 0 to >= 0.
function (mutable pd: &PollDesc).publish_info() {
    let mutable info: uint32 = 0
    if pd.closing {
        info |= POLL_CLOSING
    }
    if pd.rd < 0 {
        info |= POLL_EXPIRED_READ_DEADLINE
    }
    if pd.wd < 0 {
        info |= POLL_EXPIRED_WRITE_DEADLINE
    }
    info |= ((pd.fdseq.load() & POLL_FD_SEQ_MASK) as uint32) << POLL_FD_SEQ
    let mutable x = pd.atomic_info.load()
    while not pd.atomic_info.compare_and_swap(x, (x & POLL_EVENT_ERR) | info) {
        x = pd.atomic_info.load()
    }
}

// PollDesc.set_event_err sets the result of pd.info().eventErr() to b.
// We only change the error bit if seq == 0 or if seq matches pollFDSeq
// (issue #59545).
function (mutable pd: &PollDesc).set_event_err(b: boolean, seq: uintptr) {
    let m_seq = (seq & POLL_FD_SEQ_MASK) as uint32
    let mutable x = pd.atomic_info.load()
    let x_seq = (x >> POLL_FD_SEQ) & POLL_FD_SEQ_MASK
    if seq != 0 and x_seq != m_seq {
        return
    }
    while (x & POLL_EVENT_ERR != 0) != b and not pd.atomic_info.compare_and_swap(x, x ^ POLL_EVENT_ERR) {
        x = pd.atomic_info.load()
        let x_seq = (x >> POLL_FD_SEQ) & POLL_FD_SEQ_MASK
        if seq != 0 and x_seq != m_seq {
            return
        }
    }
}

struct PollCache {
    lock: Mutex_inner,
    first: &PollDesc,
}

//x:linkname netpoll_init_lock runtime.netpollInitLock
let mutable netpoll_init_lock: Mutex_inner

//x:linkname netpoll_inited runtime.netpollInited
let mutable netpoll_inited: atomic::Uint32

let mutable pollcache: PollCache

let mutable netpoll_waiters: atomic::Uint32

//x:linkname poll_runtime_poll_server_init internal/poll.runtime_pollServerInit
function poll_runtime_poll_server_init() {
    netpoll_generic_init_inner()
}

//x:linkname netpoll_generic_init_inner runtime.netpollGenericInit
function netpoll_generic_init_inner() {
    if netpoll_inited.load() == 0 {
        lock_init(&netpoll_init_lock, LOCK_RANK_NETPOLL_INIT)
        lock_init(&pollcache.lock, LOCK_RANK_POLL_CACHE)
        lock_inner(&netpoll_init_lock)
        if netpoll_inited.load() == 0 {
            netpollinit()
            netpoll_inited.store(1)
        }
        unlock_inner(&netpoll_init_lock)
    }
}

function netpollinited() -> boolean {
    return netpoll_inited.load() != 0
}

// poll_runtime_is_poll_server_descriptor reports whether fd is a
// descriptor being used by netpoll.
function poll_runtime_is_poll_server_descriptor(fd: uintptr) -> boolean {
    return netpoll_is_poll_descriptor(fd)
}

//x:linkname poll_runtime_poll_open internal/poll.runtime_pollOpen
function poll_runtime_poll_open(fd: uintptr) -> (&PollDesc, integer) {
    let mutable pd = pollcache.alloc()
    lock_inner(&pd.lock)
    let wg = pd.wg.load()
    if wg != PD_NIL and wg != PD_READY {
        throw("runtime: blocked write on free polldesc")
    }
    let rg = pd.rg.load()
    if rg != PD_NIL and rg != PD_READY {
        throw("runtime: blocked read on free polldesc")
    }
    pd.fd = fd
    if pd.fdseq.load() == 0 {
        pd.fdseq.store(1)
    }
    pd.closing = false
    pd.set_event_err(false, 0)
    pd.rseq += 1
    pd.rg.store(PD_NIL)
    pd.rd = 0
    pd.wseq += 1
    pd.wg.store(PD_NIL)
    pd.wd = 0
    pd.self = pd
    pd.publish_info()
    unlock_inner(&pd.lock)
    let errno = netpollopen(fd, pd)
    if errno != 0 {
        pollcache.free(pd)
        return (nil, errno as integer)
    }
    return (pd, 0)
}

//x:linkname poll_runtime_poll_close internal/poll.runtime_pollClose
function poll_runtime_poll_close(mutable pd: &PollDesc) {
    if not pd.closing {
        throw("runtime: close polldesc w/o unblock")
    }
    let wg = pd.wg.load()
    if wg != PD_NIL and wg != PD_READY {
        throw("runtime: blocked write on closing polldesc")
    }
    let rg = pd.rg.load()
    if rg != PD_NIL and rg != PD_READY {
        throw("runtime: blocked read on closing polldesc")
    }
    netpollclose(pd.fd)
    pollcache.free(pd)
}

function (mutable c: &PollCache).free(mutable pd: &PollDesc) {
    lock_inner(&pd.lock)
    let mutable fdseq = pd.fdseq.load()
    fdseq = (fdseq + 1) & ((1 << TAG_BITS) - 1)
    pd.fdseq.store(fdseq)
    pd.publish_info()
    unlock_inner(&pd.lock)
    lock_inner(&c.lock)
    pd.link = c.first
    c.first = pd
    unlock_inner(&c.lock)
}

// poll_runtime_pollReset, which is internal/poll.runtime_pollReset,
// prepares a descriptor for polling in mode, which is 'r' or 'w'.
// This returns an error code; the codes are defined above.
//x:linkname poll_runtime_poll_reset internal/poll.runtime_pollReset
function poll_runtime_poll_reset(mutable pd: &PollDesc, mode: integer) -> integer {
    let errcode = netpollcheckerr(pd, mode as int32)
    if errcode != POLL_NO_ERROR {
        return errcode
    }
    if mode == 'r' {
        pd.rg.store(PD_NIL)
    } else if mode == 'w' {
        pd.wg.store(PD_NIL)
    }
    return POLL_NO_ERROR
}

// poll_runtime_pollWait, which is internal/poll.runtime_pollWait,
// waits for a descriptor to be ready for reading or writing,
// according to mode, which is 'r' or 'w'.
// This returns an error code; the codes are defined above.
//x:linkname poll_runtime_poll_wait internal/poll.runtime_pollWait
function poll_runtime_poll_wait(pd: &PollDesc, mode: integer) -> integer {
    let mutable errcode = netpollcheckerr(pd, mode as int32)
    if errcode != POLL_NO_ERROR {
        return errcode
    }
    if GOOS == "solaris" or GOOS == "illumos" or GOOS == "aix" or GOOS == "wasip1" {
        netpollarm(pd, mode)
    }
    while not netpollblock(pd, mode as int32, false) {
        errcode = netpollcheckerr(pd, mode as int32)
        if errcode != POLL_NO_ERROR {
            return errcode
        }
    }
    return POLL_NO_ERROR
}

//x:linkname poll_runtime_poll_wait_canceled internal/poll.runtime_pollWaitCanceled
function poll_runtime_poll_wait_canceled(pd: &PollDesc, mode: integer) {
    while not netpollblock(pd, mode as int32, true) {
    }
}

//x:linkname poll_runtime_poll_set_deadline internal/poll.runtime_pollSetDeadline
function poll_runtime_poll_set_deadline(mutable pd: &PollDesc, mutable d: int64, mode: integer) {
    lock_inner(&pd.lock)
    if pd.closing {
        unlock_inner(&pd.lock)
        return
    }
    let rd0 = pd.rd
    let wd0 = pd.wd
    let combo0 = rd0 > 0 and rd0 == wd0
    if d > 0 {
        d += nanotime_inner()
        if d <= 0 {
            d = (1 << 63) - 1
        }
    }
    if mode == 'r' or mode == 'r' + 'w' {
        pd.rd = d
    }
    if mode == 'w' or mode == 'r' + 'w' {
        pd.wd = d
    }
    pd.publish_info()
    let combo = pd.rd > 0 and pd.rd == pd.wd
    let mutable rtf = netpoll_read_deadline
    if combo {
        rtf = netpoll_deadline
    }
    if not pd.rrun {
        if pd.rd > 0 {
            pd.rt.modify(pd.rd, 0, rtf, pd.make_arg(), pd.rseq)
            pd.rrun = true
        }
    } else if pd.rd != rd0 or combo != combo0 {
        pd.rseq += 1
        if pd.rd > 0 {
            pd.rt.modify(pd.rd, 0, rtf, pd.make_arg(), pd.rseq)
        } else {
            pd.rt.stop()
            pd.rrun = false
        }
    }
    if not pd.wrun {
        if pd.wd > 0 and not combo {
            pd.wt.modify(pd.wd, 0, netpoll_write_deadline, pd.make_arg(), pd.wseq)
            pd.wrun = true
        }
    } else if pd.wd != wd0 or combo != combo0 {
        pd.wseq += 1
        if pd.wd > 0 and not combo {
            pd.wt.modify(pd.wd, 0, netpoll_write_deadline, pd.make_arg(), pd.wseq)
        } else {
            pd.wt.stop()
            pd.wrun = false
        }
    }
    let mutable delta = 0 as int32
    let mutable rg: &G_inner = nil
    let mutable wg: &G_inner = nil
    if pd.rd < 0 {
        rg = netpollunblock(pd, 'r', false, &delta)
    }
    if pd.wd < 0 {
        wg = netpollunblock(pd, 'w', false, &delta)
    }
    unlock_inner(&pd.lock)
    if rg != nil {
        netpollgoready(rg, 3)
    }
    if wg != nil {
        netpollgoready(wg, 3)
    }
    netpoll_adjust_waiters(delta)
}

//x:linkname poll_runtime_poll_unblock internal/poll.runtime_pollUnblock
function poll_runtime_poll_unblock(mutable pd: &PollDesc) {
    lock_inner(&pd.lock)
    if pd.closing {
        throw("runtime: unblock on closing polldesc")
    }
    pd.closing = true
    pd.rseq += 1
    pd.wseq += 1
    let mutable rg: &G_inner = nil
    let mutable wg: &G_inner = nil
    pd.publish_info()
    let mutable delta = 0 as int32
    rg = netpollunblock(pd, 'r', false, &delta)
    wg = netpollunblock(pd, 'w', false, &delta)
    if pd.rrun {
        pd.rt.stop()
        pd.rrun = false
    }
    if pd.wrun {
        pd.wt.stop()
        pd.wrun = false
    }
    unlock_inner(&pd.lock)
    if rg != nil {
        netpollgoready(rg, 3)
    }
    if wg != nil {
        netpollgoready(wg, 3)
    }
    netpoll_adjust_waiters(delta)
}

// netpollready is called by the platform-specific netpoll function.
// It declares that the fd associated with pd is ready for I/O.
// The toRun argument is used to build a list of tasks to return
// from netpoll. The mode argument is 'r', 'w', or 'r'+'w' to indicate
// whether the fd is ready for reading or writing or both.
// This returns a delta to apply to netpollWaiters.
// This may run while the world is stopped, so write barriers are not allowed.
//x:nowritebarrier
function netpollready(mutable to_run: &GList, pd: &PollDesc, mode: int32) -> int32 {
    let mutable delta = 0 as int32
    let mutable rg: &G_inner = nil
    let mutable wg: &G_inner = nil
    if mode == 'r' or mode == 'r' + 'w' {
        rg = netpollunblock(pd, 'r', true, &delta)
    }
    if mode == 'w' or mode == 'r' + 'w' {
        wg = netpollunblock(pd, 'w', true, &delta)
    }
    if rg != nil {
        to_run.push(rg)
    }
    if wg != nil {
        to_run.push(wg)
    }
    return delta
}

function netpollcheckerr(mutable pd: &PollDesc, mode: int32) -> integer {
    let info = pd.info()
    if info.closing() {
        return POLL_ERR_CLOSING
    }
    if (mode == 'r' and info.expired_read_deadline()) or (mode == 'w' and info.expired_write_deadline()) {
        return POLL_ERR_TIMEOUT
    }
    if mode == 'r' and info.event_err() {
        return POLL_ERR_NOT_POLLABLE
    }
    return POLL_NO_ERROR
}

function netpollblockcommit(gp: &G_inner, gpp: unsafe::Pointer) -> boolean {
    let r = atomic::casuintptr(gpp as &uintptr, PD_WAIT, gp as unsafe::Pointer as uintptr)
    if r {
        netpoll_adjust_waiters(1)
    }
    return r
}

function netpollgoready(gp: &G_inner, traceskip: integer) {
    goready(gp, traceskip + 1)
}

// returns true if IO is ready, or false if timed out or closed
// waitio - wait only for completed IO, ignore errors
// Concurrent calls to netpollblock in the same mode are forbidden, as pollDesc
// can hold only a single waiting task for each mode.
function netpollblock(mutable pd: &PollDesc, mode: int32, waitio: boolean) -> boolean {
    let mutable gpp = &pd.rg
    if mode == 'w' {
        gpp = &pd.wg
    }
    loop {
        if gpp.compare_and_swap(PD_READY, PD_NIL) {
            return true
        }
        if gpp.compare_and_swap(PD_NIL, PD_WAIT) {
            break
        }
        {
            let v = gpp.load()
            if v != PD_READY and v != PD_NIL {
                throw("runtime: double wait")
            }
        }
    }
    if waitio or netpollcheckerr(pd, mode) == POLL_NO_ERROR {
        gopark(netpollblockcommit, gpp as unsafe::Pointer, WAIT_REASON_IO_WAIT, TRACE_BLOCK_NET, 5)
    }
    let old = gpp.swap(PD_NIL)
    if old > PD_WAIT {
        throw("runtime: corrupted polldesc")
    }
    return old == PD_READY
}

// netpollunblock moves either pd.rg (if mode == 'r') or
// pd.wg (if mode == 'w') into the pdReady state.
// This returns any task blocked on pd.{rg,wg}.
// It adds any adjustment to netpollWaiters to *delta;
// this adjustment should be applied after the task has
// been marked ready.
function netpollunblock(mutable pd: &PollDesc, mode: int32, ioready: boolean, mutable delta: &int32) -> &G_inner {
    let mutable gpp = &pd.rg
    if mode == 'w' {
        gpp = &pd.wg
    }
    loop {
        let mutable old = gpp.load()
        if old == PD_READY {
            return nil
        }
        if old == PD_NIL and not ioready {
            return nil
        }
        let mutable new = PD_NIL
        if ioready {
            new = PD_READY
        }
        if gpp.compare_and_swap(old, new) {
            if old == PD_WAIT {
                old = PD_NIL
            } else if old != PD_NIL {
                *delta -= 1
            }
            return old as unsafe::Pointer as &G_inner
        }
    }
}

function netpolldeadlineimpl(mutable pd: &PollDesc, seq: uintptr, read: boolean, write: boolean) {
    lock_inner(&pd.lock)
    let mutable current_seq = pd.rseq
    if not read {
        current_seq = pd.wseq
    }
    if seq != current_seq {
        unlock_inner(&pd.lock)
        return
    }
    let mutable delta = 0 as int32
    let mutable rg: &G_inner = nil
    if read {
        if pd.rd <= 0 or not pd.rrun {
            throw("runtime: inconsistent read deadline")
        }
        pd.rd = -1
        pd.publish_info()
        rg = netpollunblock(pd, 'r', false, &delta)
    }
    let mutable wg: &G_inner = nil
    if write {
        if pd.wd <= 0 or (not pd.wrun and not read) {
            throw("runtime: inconsistent write deadline")
        }
        pd.wd = -1
        pd.publish_info()
        wg = netpollunblock(pd, 'w', false, &delta)
    }
    unlock_inner(&pd.lock)
    if rg != nil {
        netpollgoready(rg, 0)
    }
    if wg != nil {
        netpollgoready(wg, 0)
    }
    netpoll_adjust_waiters(delta)
}

//x:linkname netpoll_deadline runtime.netpollDeadline
function netpoll_deadline(arg: any, seq: uintptr, delta: int64) {
    netpolldeadlineimpl(assert_as<&PollDesc>(arg), seq, true, true)
}

//x:linkname netpoll_read_deadline runtime.netpollReadDeadline
function netpoll_read_deadline(arg: any, seq: uintptr, delta: int64) {
    netpolldeadlineimpl(assert_as<&PollDesc>(arg), seq, true, false)
}

//x:linkname netpoll_write_deadline runtime.netpollWriteDeadline
function netpoll_write_deadline(arg: any, seq: uintptr, delta: int64) {
    netpolldeadlineimpl(assert_as<&PollDesc>(arg), seq, false, true)
}

//x:linkname netpoll_any_waiters runtime.netpollAnyWaiters
// netpoll_any_waiters reports whether any tasks are waiting for I/O.
function netpoll_any_waiters() -> boolean {
    return netpoll_waiters.load() > 0
}

//x:linkname netpoll_adjust_waiters runtime.netpollAdjustWaiters
// netpoll_adjust_waiters adds delta to netpollWaiters.
function netpoll_adjust_waiters(delta: int32) {
    if delta != 0 {
        netpoll_waiters.add(delta)
    }
}

function (mutable c: &PollCache).alloc() -> &PollDesc {
    lock_inner(&c.lock)
    if c.first == nil {
        const PD_SIZE = unsafe::sizeof(PollDescPadded_netpoll_0 {})
        let mutable n = POLL_BLOCK_SIZE / PD_SIZE
        if n == 0 {
            n = 1
        }
        let mem = persistentalloc(n * PD_SIZE, TAG_ALIGN_inner, &memstats.other_sys)
        {
            let mutable i = 0 as uintptr
            while i < n {
                let mutable pd = add(mem, i * PD_SIZE) as &PollDesc
                lock_init(&pd.lock, LOCK_RANK_POLL_DESC)
                pd.rt.init(nil, nil)
                pd.wt.init(nil, nil)
                pd.link = c.first
                c.first = pd
                i += 1
            }
        }
    }
    let pd = c.first
    c.first = pd.link
    unlock_inner(&c.lock)
    return pd
}

// PollDesc.make_arg converts pd to an interface{}.
// makeArg does not do any allocation. Normally, such
// a conversion requires an allocation because pointers to
// types which embed internal/runtime/sys.NotInHeap (which pollDesc is)
// must be stored in interfaces indirectly. See issue 42076.
function (mutable pd: &PollDesc).make_arg() -> any {
    let mutable i: any = nil
    let mutable x = (&i) as unsafe::Pointer as &Eface
    x.type = pd_type
    x.data = (&pd.self) as unsafe::Pointer
    return i
}

//x:linkname pd_eface runtime.pdEface
let mutable pd_eface: any = nil as &PollDesc

//x:linkname pd_type runtime.pdType
let pd_type: &Type = eface_of(&pd_eface).type

struct PollDescPadded_netpoll_0 {
    poll_desc: PollDesc,
    pad: [byte; TAG_ALIGN_inner - unsafe::sizeof(PollDesc {})],
}

function (self_recv: &PollDescPadded_netpoll_0).info() -> PollInfo {
    return self_recv.poll_desc.info()
}

function (self_recv: &PollDescPadded_netpoll_0).make_arg() -> any {
    return self_recv.poll_desc.make_arg()
}

function (self_recv: &PollDescPadded_netpoll_0).publish_info() {
    self_recv.poll_desc.publish_info()
}

function (self_recv: &PollDescPadded_netpoll_0).set_event_err(b: boolean, seq: uintptr) {
    self_recv.poll_desc.set_event_err(b, seq)
}

//x:linkname netpoll_waiters runtime.netpollWaiters
//x:linkname poll_runtime_is_poll_server_descriptor internal/poll.runtime_isPollServerDescriptor
