// Copyright 2014 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.3 — src/runtime/chan.x
module runtime

import internal.abi
import internal.runtime.atomic
import internal.runtime.math
import internal.runtime.sys
import unsafe

const MAX_ALIGN = 8

const HCHAN_SIZE = unsafe::sizeof(Hchan {}) + ((-(unsafe::sizeof(Hchan {}) as integer) & (MAX_ALIGN - 1)) as uintptr)

const DEBUG_CHAN = false

struct Hchan {
    qcount: uint,
    dataqsiz: uint,
    buf: unsafe::Pointer,
    elemsize: uint16,
    closed: uint32,
    timer: &Timer,
    elemtype: &Type,
    sendx: uint,
    recvx: uint,
    recvq: Waitq,
    sendq: Waitq,
    bubble: &SynctestBubble,
    lock: Mutex_inner,
}

struct Waitq {
    first: &Sudog,
    last: &Sudog,
}

//x:linkname reflect_makechan reflect.makechan
function reflect_makechan(t: &Chantype, size: integer) -> &Hchan {
    return makechan(t, size)
}

function makechan64(t: &Chantype, size: int64) -> &Hchan {
    if size as integer as int64 != size {
        panic("makechan: size out of range" as PlainError)
    }
    return makechan(t, size as integer)
}

function makechan(t: &Chantype, size: integer) -> &Hchan {
    let mutable elem = t.elem
    if elem.size_ >= 1 << 16 {
        throw("makechan: invalid channel element type")
    }
    if HCHAN_SIZE % MAX_ALIGN != 0 or elem.align_ > MAX_ALIGN {
        throw("makechan: bad alignment")
    }
    let (mem, overflow) = math::mul_uintptr(elem.size_, size as uintptr)
    if overflow or mem > MAX_ALLOC - HCHAN_SIZE or size < 0 {
        panic("makechan: size out of range" as PlainError)
    }
    let mutable c: &Hchan = nil
    when {
        mem == 0 => {
            c = mallocgc(HCHAN_SIZE, nil, true) as &Hchan
            c.buf = c.raceaddr()
        }
        not elem.pointers() => {
            c = mallocgc(HCHAN_SIZE + mem, nil, true) as &Hchan
            c.buf = add(c as unsafe::Pointer, HCHAN_SIZE)
        }
        _ => {
            c = &Hchan {}
            c.buf = mallocgc(mem, elem, true)
        }
    }
    c.elemsize = elem.size_ as uint16
    c.elemtype = elem
    c.dataqsiz = size as uint
    {
        let b = getg_inner().bubble
        if b != nil {
            c.bubble = b
        }
    }
    lock_init(&c.lock, LOCK_RANK_HCHAN)
    if DEBUG_CHAN {
        print("makechan: chan=", c, "; elemsize=", elem.size_, "; dataqsiz=", size, "\n")
    }
    return c
}

// chanbuf(c, i) is pointer to the i'th slot in the buffer.
// chanbuf should be an internal detail,
// but widely used packages access it using linkname.
// Notable members of the hall of shame include:
// - github.com/fjl/memsize
// Do not remove or change the type signature.
// See go.dev/issue/67401.
//x:linkname chanbuf runtime.chanbuf
function chanbuf(c: &Hchan, i: uint) -> unsafe::Pointer {
    return add(c.buf, (i as uintptr) * (c.elemsize as uintptr))
}

// full reports whether a send on c would block (that is, the channel is full).
// It uses a single word-sized read of mutable state, so although
// the answer is instantaneously true, the correct answer may have changed
// by the time the calling function receives the return value.
function full(c: &Hchan) -> boolean {
    if c.dataqsiz == 0 {
        return c.recvq.first == nil
    }
    return c.qcount == c.dataqsiz
}

// entry point for c <- x from compiled code.
//x:nosplit
function chansend1(c: &Hchan, elem: unsafe::Pointer) {
    chansend(c, elem, true, sys::get_caller_pc())
}

// generic single channel send/recv
// If block is not nil,
// then the protocol will not
// sleep but return if it could
// not complete.
// sleep can wake up with g.param == nil
// when a channel involved in the sleep has
// been closed.  it is easiest to loop and re-run
// the operation; we'll see that it's now closed.
function chansend(mutable c: &Hchan, ep: unsafe::Pointer, block: boolean, callerpc: uintptr) -> boolean {
    if c == nil {
        if not block {
            return false
        }
        gopark(nil, nil, WAIT_REASON_CHAN_SEND_NIL_CHAN, TRACE_BLOCK_FOREVER, 2)
        throw("unreachable")
    }
    if DEBUG_CHAN {
        print("chansend: chan=", c, "\n")
    }
    if RACEENABLED_inner {
        racereadpc(c.raceaddr(), callerpc, abi::func_pcabi_internal(chansend))
    }
    if c.bubble != nil and getg_inner().bubble != c.bubble {
        fatal("send on synctest channel from outside bubble")
    }
    if not block and c.closed == 0 and full(c) {
        return false
    }
    let mutable t0: int64 = 0
    if blockprofilerate > 0 {
        t0 = cputicks_inner()
    }
    lock_inner(&c.lock)
    if c.closed != 0 {
        unlock_inner(&c.lock)
        panic("send on closed channel" as PlainError)
    }
    {
        let sg = c.recvq.dequeue()
        if sg != nil {
            send(c, sg, ep, function() {
                unlock_inner(&c.lock)
            }, 3)
            return true
        }
    }
    if c.qcount < c.dataqsiz {
        let qp = chanbuf(c, c.sendx)
        if RACEENABLED_inner {
            racenotify(c, c.sendx, nil)
        }
        typedmemmove(c.elemtype, qp, ep)
        c.sendx += 1
        if c.sendx == c.dataqsiz {
            c.sendx = 0
        }
        c.qcount += 1
        unlock_inner(&c.lock)
        return true
    }
    if not block {
        unlock_inner(&c.lock)
        return false
    }
    let mutable gp = getg_inner()
    let mutable mysg = acquire_sudog()
    mysg.releasetime = 0
    if t0 != 0 {
        mysg.releasetime = -1
    }
    mysg.elem.set(ep)
    mysg.waitlink = nil
    mysg.g = gp
    mysg.is_select = false
    mysg.c.set(c)
    gp.waiting = mysg
    gp.param = nil
    c.sendq.enqueue(mysg)
    gp.parking_on_chan.store(true)
    let mutable reason = WAIT_REASON_CHAN_SEND
    if c.bubble != nil {
        reason = WAIT_REASON_SYNCTEST_CHAN_SEND
    }
    gopark(chanparkcommit, (&c.lock) as unsafe::Pointer, reason, TRACE_BLOCK_CHAN_SEND, 2)
    keep_alive(ep)
    if mysg != gp.waiting {
        throw("G waiting list is corrupted")
    }
    gp.waiting = nil
    gp.active_stack_chans = false
    let closed = not mysg.success
    gp.param = nil
    if mysg.releasetime > 0 {
        blockevent(mysg.releasetime - t0, 2)
    }
    mysg.c.set(nil)
    release_sudog(mysg)
    if closed {
        if c.closed == 0 {
            throw("chansend: spurious wakeup")
        }
        panic("send on closed channel" as PlainError)
    }
    return true
}

// send processes a send operation on an empty channel c.
// The value ep sent by the sender is copied to the receiver sg.
// The receiver is then woken up to go on its merry way.
// Channel c must be empty and locked.  send unlocks c with unlockf.
// sg must already be dequeued from c.
// ep must be non-nil and point to the heap or the caller's stack.
function send(mutable c: &Hchan, mutable sg: &Sudog, ep: unsafe::Pointer, unlockf: () -> unit, skip: integer) {
    if c.bubble != nil and getg_inner().bubble != c.bubble {
        unlockf()
        fatal("send on synctest channel from outside bubble")
    }
    if RACEENABLED_inner {
        if c.dataqsiz == 0 {
            racesync(c, sg)
        } else {
            racenotify(c, c.recvx, nil)
            racenotify(c, c.recvx, sg)
            c.recvx += 1
            if c.recvx == c.dataqsiz {
                c.recvx = 0
            }
            c.sendx = c.recvx
        }
    }
    if sg.elem.get() != nil {
        send_direct(c.elemtype, sg, ep)
        sg.elem.set(nil)
    }
    let mutable gp = sg.g
    unlockf()
    gp.param = sg as unsafe::Pointer
    sg.success = true
    if sg.releasetime != 0 {
        sg.releasetime = cputicks_inner()
    }
    goready(gp, skip + 1)
}

// timerchandrain removes all elements in channel c's buffer.
// It reports whether any elements were removed.
// Because it is only intended for timers, it does not
// handle waiting senders at all (all timer channels
// use non-blocking sends to fill the buffer).
function timerchandrain(mutable c: &Hchan) -> boolean {
    if atomic::loaduint(&c.qcount) == 0 {
        return false
    }
    lock_inner(&c.lock)
    let mutable any_val = false
    while c.qcount > 0 {
        any_val = true
        typedmemclr(c.elemtype, chanbuf(c, c.recvx))
        c.recvx += 1
        if c.recvx == c.dataqsiz {
            c.recvx = 0
        }
        c.qcount -= 1
    }
    unlock_inner(&c.lock)
    return any_val
}

//x:linkname send_direct runtime.sendDirect
function send_direct(t: &Type, mutable sg: &Sudog, src: unsafe::Pointer) {
    let dst = sg.elem.get()
    type_bits_bulk_barrier(t, dst as uintptr, src as uintptr, t.size_)
    memmove_inner(dst, src, t.size_)
}

//x:linkname recv_direct runtime.recvDirect
function recv_direct(t: &Type, mutable sg: &Sudog, dst: unsafe::Pointer) {
    let src = sg.elem.get()
    type_bits_bulk_barrier(t, dst as uintptr, src as uintptr, t.size_)
    memmove_inner(dst, src, t.size_)
}

function closechan(mutable c: &Hchan) {
    if c == nil {
        panic("close of nil channel" as PlainError)
    }
    if c.bubble != nil and getg_inner().bubble != c.bubble {
        fatal("close of synctest channel from outside bubble")
    }
    lock_inner(&c.lock)
    if c.closed != 0 {
        unlock_inner(&c.lock)
        panic("close of closed channel" as PlainError)
    }
    if RACEENABLED_inner {
        let callerpc = sys::get_caller_pc()
        racewritepc(c.raceaddr(), callerpc, abi::func_pcabi_internal(closechan))
        racerelease(c.raceaddr())
    }
    c.closed = 1
    let mutable glist = GList {}
    loop {
        let mutable sg = c.recvq.dequeue()
        if sg == nil {
            break
        }
        if sg.elem.get() != nil {
            typedmemclr(c.elemtype, sg.elem.get())
            sg.elem.set(nil)
        }
        if sg.releasetime != 0 {
            sg.releasetime = cputicks_inner()
        }
        let mutable gp = sg.g
        gp.param = sg as unsafe::Pointer
        sg.success = false
        if RACEENABLED_inner {
            raceacquireg(gp, c.raceaddr())
        }
        glist.push(gp)
    }
    loop {
        let mutable sg = c.sendq.dequeue()
        if sg == nil {
            break
        }
        sg.elem.set(nil)
        if sg.releasetime != 0 {
            sg.releasetime = cputicks_inner()
        }
        let mutable gp = sg.g
        gp.param = sg as unsafe::Pointer
        sg.success = false
        if RACEENABLED_inner {
            raceacquireg(gp, c.raceaddr())
        }
        glist.push(gp)
    }
    unlock_inner(&c.lock)
    while not glist.empty() {
        let mutable gp = glist.pop()
        gp.schedlink = 0
        goready(gp, 3)
    }
}

// empty reports whether a read from c would block (that is, the channel is
// empty).  It is atomically correct and sequentially consistent at the moment
// it returns, but since the channel is unlocked, the channel may become
// non-empty immediately afterward.
function empty(mutable c: &Hchan) -> boolean {
    if c.dataqsiz == 0 {
        return atomic::loadp((&c.sendq.first) as unsafe::Pointer) == nil
    }
    if c.timer != nil {
        c.timer.maybe_run_chan(c)
    }
    return atomic::loaduint(&c.qcount) == 0
}

// entry points for <- c from compiled code.
//x:nosplit
function chanrecv1(c: &Hchan, elem: unsafe::Pointer) {
    chanrecv(c, elem, true)
}

//x:nosplit
function chanrecv2(c: &Hchan, elem: unsafe::Pointer) -> boolean {
    let mutable received: boolean = false
    (_, received) = chanrecv(c, elem, true)
    return received
}

// chanrecv receives on channel c and writes the received data to ep.
// ep may be nil, in which case received data is ignored.
// If block == false and no elements are available, returns (false, false).
// Otherwise, if c is closed, zeros *ep and returns (true, false).
// Otherwise, fills in *ep with an element and returns (true, true).
// A non-nil ep must point to the heap or the caller's stack.
function chanrecv(mutable c: &Hchan, ep: unsafe::Pointer, block: boolean) -> (boolean, boolean) {
    let selected: boolean = false
    let received: boolean = false
    if DEBUG_CHAN {
        print("chanrecv: chan=", c, "\n")
    }
    if c == nil {
        if not block {
            return (selected, received)
        }
        gopark(nil, nil, WAIT_REASON_CHAN_RECEIVE_NIL_CHAN, TRACE_BLOCK_FOREVER, 2)
        throw("unreachable")
    }
    if c.bubble != nil and getg_inner().bubble != c.bubble {
        fatal("receive on synctest channel from outside bubble")
    }
    if c.timer != nil {
        c.timer.maybe_run_chan(c)
    }
    if not block and empty(c) {
        if atomic::load(&c.closed) == 0 {
            return (selected, received)
        }
        if empty(c) {
            if RACEENABLED_inner {
                raceacquire(c.raceaddr())
            }
            if ep != nil {
                typedmemclr(c.elemtype, ep)
            }
            return (true, false)
        }
    }
    let mutable t0: int64 = 0
    if blockprofilerate > 0 {
        t0 = cputicks_inner()
    }
    lock_inner(&c.lock)
    if c.closed != 0 {
        if c.qcount == 0 {
            if RACEENABLED_inner {
                raceacquire(c.raceaddr())
            }
            unlock_inner(&c.lock)
            if ep != nil {
                typedmemclr(c.elemtype, ep)
            }
            return (true, false)
        }
    } else {
        {
            let sg = c.sendq.dequeue()
            if sg != nil {
                recv(c, sg, ep, function() {
                    unlock_inner(&c.lock)
                }, 3)
                return (true, true)
            }
        }
    }
    if c.qcount > 0 {
        let qp = chanbuf(c, c.recvx)
        if RACEENABLED_inner {
            racenotify(c, c.recvx, nil)
        }
        if ep != nil {
            typedmemmove(c.elemtype, ep, qp)
        }
        typedmemclr(c.elemtype, qp)
        c.recvx += 1
        if c.recvx == c.dataqsiz {
            c.recvx = 0
        }
        c.qcount -= 1
        unlock_inner(&c.lock)
        return (true, true)
    }
    if not block {
        unlock_inner(&c.lock)
        return (false, false)
    }
    let mutable gp = getg_inner()
    let mutable mysg = acquire_sudog()
    mysg.releasetime = 0
    if t0 != 0 {
        mysg.releasetime = -1
    }
    mysg.elem.set(ep)
    mysg.waitlink = nil
    gp.waiting = mysg
    mysg.g = gp
    mysg.is_select = false
    mysg.c.set(c)
    gp.param = nil
    c.recvq.enqueue(mysg)
    if c.timer != nil {
        block_timer_chan(c)
    }
    gp.parking_on_chan.store(true)
    let mutable reason = WAIT_REASON_CHAN_RECEIVE
    if c.bubble != nil {
        reason = WAIT_REASON_SYNCTEST_CHAN_RECEIVE
    }
    gopark(chanparkcommit, (&c.lock) as unsafe::Pointer, reason, TRACE_BLOCK_CHAN_RECV, 2)
    if mysg != gp.waiting {
        throw("G waiting list is corrupted")
    }
    if c.timer != nil {
        unblock_timer_chan(c)
    }
    gp.waiting = nil
    gp.active_stack_chans = false
    if mysg.releasetime > 0 {
        blockevent(mysg.releasetime - t0, 2)
    }
    let success = mysg.success
    gp.param = nil
    mysg.c.set(nil)
    release_sudog(mysg)
    return (true, success)
}

// recv processes a receive operation on a full channel c.
// There are 2 parts:
// 1. The value sent by the sender sg is put into the channel
// and the sender is woken up to go on its merry way.
// 2. The value received by the receiver (the current G) is
// written to ep.
// For synchronous channels, both values are the same.
// For asynchronous channels, the receiver gets its data from
// the channel buffer and the sender's data is put in the
// channel buffer.
// Channel c must be full and locked. recv unlocks c with unlockf.
// sg must already be dequeued from c.
// A non-nil ep must point to the heap or the caller's stack.
function recv(mutable c: &Hchan, mutable sg: &Sudog, ep: unsafe::Pointer, unlockf: () -> unit, skip: integer) {
    if c.bubble != nil and getg_inner().bubble != c.bubble {
        unlockf()
        fatal("receive on synctest channel from outside bubble")
    }
    if c.dataqsiz == 0 {
        if RACEENABLED_inner {
            racesync(c, sg)
        }
        if ep != nil {
            recv_direct(c.elemtype, sg, ep)
        }
    } else {
        let qp = chanbuf(c, c.recvx)
        if RACEENABLED_inner {
            racenotify(c, c.recvx, nil)
            racenotify(c, c.recvx, sg)
        }
        if ep != nil {
            typedmemmove(c.elemtype, ep, qp)
        }
        typedmemmove(c.elemtype, qp, sg.elem.get())
        c.recvx += 1
        if c.recvx == c.dataqsiz {
            c.recvx = 0
        }
        c.sendx = c.recvx
    }
    sg.elem.set(nil)
    let mutable gp = sg.g
    unlockf()
    gp.param = sg as unsafe::Pointer
    sg.success = true
    if sg.releasetime != 0 {
        sg.releasetime = cputicks_inner()
    }
    goready(gp, skip + 1)
}

function chanparkcommit(mutable gp: &G_inner, chan_lock: unsafe::Pointer) -> boolean {
    gp.active_stack_chans = true
    gp.parking_on_chan.store(false)
    unlock_inner(chan_lock as &Mutex_inner)
    return true
}

// compiler implements
// select {
// case c <- v:
// ... foo
// default:
// ... bar
// }
// as
// if selectnbsend(c, v) {
// ... foo
// } else {
// ... bar
// }
function selectnbsend(c: &Hchan, elem: unsafe::Pointer) -> boolean {
    return chansend(c, elem, false, sys::get_caller_pc())
}

// compiler implements
// select {
// case v, ok = <-c:
// ... foo
// default:
// ... bar
// }
// as
// if selected, ok = selectnbrecv(&v, c); selected {
// ... foo
// } else {
// ... bar
// }
function selectnbrecv(elem: unsafe::Pointer, c: &Hchan) -> (boolean, boolean) {
    return chanrecv(c, elem, false)
}

//x:linkname reflect_chansend reflect.chansend0
function reflect_chansend(c: &Hchan, elem: unsafe::Pointer, nb: boolean) -> boolean {
    return chansend(c, elem, not nb, sys::get_caller_pc())
}

//x:linkname reflect_chanrecv reflect.chanrecv
function reflect_chanrecv(c: &Hchan, nb: boolean, elem: unsafe::Pointer) -> (boolean, boolean) {
    return chanrecv(c, elem, not nb)
}

function chanlen(c: &Hchan) -> integer {
    if c == nil or c.timer != nil {
        return 0
    }
    return c.qcount as integer
}

function chancap(c: &Hchan) -> integer {
    if c == nil or c.timer != nil {
        return 0
    }
    return c.dataqsiz as integer
}

//x:linkname reflect_chanlen reflect.chanlen
function reflect_chanlen(c: &Hchan) -> integer {
    return chanlen(c)
}

//x:linkname reflectlite_chanlen internal/reflectlite.chanlen
function reflectlite_chanlen(c: &Hchan) -> integer {
    return chanlen(c)
}

//x:linkname reflect_chancap reflect.chancap
function reflect_chancap(c: &Hchan) -> integer {
    return chancap(c)
}

//x:linkname reflect_chanclose reflect.chanclose
function reflect_chanclose(c: &Hchan) {
    closechan(c)
}

function (mutable q: &Waitq).enqueue(mutable sgp: &Sudog) {
    sgp.next = nil
    let mutable x = q.last
    if x == nil {
        sgp.prev = nil
        q.first = sgp
        q.last = sgp
        return
    }
    sgp.prev = x
    x.next = sgp
    q.last = sgp
}

function (mutable q: &Waitq).dequeue() -> &Sudog {
    loop {
        let mutable sgp = q.first
        if sgp == nil {
            return nil
        }
        let mutable y = sgp.next
        if y == nil {
            q.first = nil
            q.last = nil
        } else {
            y.prev = nil
            q.first = y
            sgp.next = nil
        }
        if sgp.is_select {
            if not sgp.g.select_done.compare_and_swap(0, 1) {
                continue
            }
        }
        return sgp
    }
}

function (mutable c: &Hchan).raceaddr() -> unsafe::Pointer {
    return (&c.buf) as unsafe::Pointer
}

function racesync(c: &Hchan, sg: &Sudog) {
    racerelease(chanbuf(c, 0))
    raceacquireg(sg.g, chanbuf(c, 0))
    racereleaseg(sg.g, chanbuf(c, 0))
    raceacquire(chanbuf(c, 0))
}

// Notify the race detector of a send or receive involving buffer entry idx
// and a channel c or its communicating partner sg.
// This function handles the special case of c.elemsize==0.
function racenotify(c: &Hchan, idx: uint, sg: &Sudog) {
    let qp = chanbuf(c, idx)
    if c.elemsize == 0 {
        if sg == nil {
            raceacquire(qp)
            racerelease(qp)
        } else {
            raceacquireg(sg.g, qp)
            racereleaseg(sg.g, qp)
        }
    } else {
        if sg == nil {
            racereleaseacquire(qp)
        } else {
            racereleaseacquireg(sg.g, qp)
        }
    }
}
