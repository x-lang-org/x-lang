// Copyright 2009 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.3 — src/runtime/select.x
module runtime

import internal.abi
import internal.runtime.sys
import unsafe

const DEBUG_SELECT = false

// Select case descriptor.
// Known to compiler.
// Changes here must also be made in src/cmd/compile/internal/walk/select.go's scasetype.
struct Scase {
    c: &Hchan,
    elem: unsafe::Pointer,
}

let chansendpc = abi::func_pcabi_internal(chansend)

let chanrecvpc = abi::func_pcabi_internal(chanrecv)

function selectsetpc(mutable pc: &uintptr) {
    *pc = sys::get_caller_pc()
}

function sellock(scases: [Scase], lockorder: [uint16]) {
    let mutable c: &Hchan = nil
    for o in lockorder {
        let c0 = scases[o].c
        if c0 != c {
            c = c0
            lock_inner(&c.lock)
        }
    }
}

function selunlock(scases: [Scase], lockorder: [uint16]) {
    {
        let mutable i = lockorder.length() - 1
        while i >= 0 {
            let mutable c = scases[lockorder[i]].c
            if i > 0 and c == scases[lockorder[i - 1]].c {
                i -= 1
                continue
            }
            unlock_inner(&c.lock)
            i -= 1
        }
    }
}

function selparkcommit(mutable gp: &G_inner, _: unsafe::Pointer) -> boolean {
    gp.active_stack_chans = true
    gp.parking_on_chan.store(false)
    let mutable lastc: &Hchan = nil
    {
        let mutable sg = gp.waiting
        while sg != nil {
            if sg.c.get() != lastc and lastc != nil {
                unlock_inner(&lastc.lock)
            }
            lastc = sg.c.get()
            sg = sg.waitlink
        }
    }
    if lastc != nil {
        unlock_inner(&lastc.lock)
    }
    return true
}

function block() {
    gopark(nil, nil, WAIT_REASON_SELECT_NO_CASES, TRACE_BLOCK_FOREVER, 1)
}

// selectgo implements the select statement.
// cas0 points to an array of type [ncases]scase, and order0 points to
// an array of type [2*ncases]uint16 where ncases must be <= 65536.
// Both reside on the task's stack (regardless of any escaping in
// selectgo).
// For race detector builds, pc0 points to an array of type
// [ncases]uintptr (also on the stack); for other builds, it's set to
// nil.
// selectgo returns the index of the chosen scase, which matches the
// ordinal position of its respective select{recv,send,default} call.
// Also, if the chosen scase was a receive operation, it reports whether
// a value was received.
function selectgo(cas0: &Scase, order0: &uint16, pc0: &uintptr, nsends: integer, nrecvs: integer, block: boolean) -> (integer, boolean) {
    let mutable gp = getg_inner()
    if DEBUG_SELECT {
        print("select: cas0=", cas0, "\n")
    }
    let cas1 = cas0 as unsafe::Pointer as &[Scase; 1 << 16]
    let order1 = order0 as unsafe::Pointer as &[uint16; 1 << 17]
    let ncases = nsends + nrecvs
    let mutable scases = cas1[..<ncases].clip()
    let mutable pollorder = order1[..<ncases].clip()
    let mutable lockorder = order1[ncases..][..<ncases].clip()
    let mutable pcs: [uintptr] = nil
    if RACEENABLED_inner and pc0 != nil {
        let pc1 = pc0 as unsafe::Pointer as &[uintptr; 1 << 16]
        pcs = pc1[..<ncases].clip()
    }
    let case_pc = function(casi: integer) -> uintptr {
        if pcs == nil {
            return 0
        }
        return pcs[casi]
    }
    let mutable t0: int64 = 0
    if blockprofilerate > 0 {
        t0 = cputicks_inner()
    }
    let mutable norder = 0
    let mutable all_synctest = true
    for i in 0..<scases.length() {
        let mutable cas = &scases[i]
        if cas.c == nil {
            cas.elem = nil
            continue
        }
        if cas.c.bubble != nil {
            if getg_inner().bubble != cas.c.bubble {
                fatal("select on synctest channel from outside bubble")
            }
        } else {
            all_synctest = false
        }
        if cas.c.timer != nil {
            cas.c.timer.maybe_run_chan(cas.c)
        }
        let j = cheaprandn((norder + 1) as uint32)
        pollorder[norder] = pollorder[j]
        pollorder[j] = i as uint16
        norder += 1
    }
    pollorder = pollorder[..<norder]
    lockorder = lockorder[..<norder]
    let mutable wait_reason = WAIT_REASON_SELECT
    if gp.bubble != nil and all_synctest {
        wait_reason = WAIT_REASON_SYNCTEST_SELECT
    }
    for i in 0..<lockorder.length() {
        let mutable j = i
        let mutable c = scases[pollorder[i]].c
        while j > 0 and scases[lockorder[(j - 1) / 2]].c.sortkey() < c.sortkey() {
            let k = (j - 1) / 2
            lockorder[j] = lockorder[k]
            j = k
        }
        lockorder[j] = pollorder[i]
    }
    {
        let mutable i = lockorder.length() - 1
        while i >= 0 {
            let o = lockorder[i]
            let mutable c = scases[o].c
            lockorder[i] = lockorder[0]
            let mutable j = 0
            loop {
                let mutable k = j * 2 + 1
                if k >= i {
                    break
                }
                if k + 1 < i and scases[lockorder[k]].c.sortkey() < scases[lockorder[k + 1]].c.sortkey() {
                    k += 1
                }
                if c.sortkey() < scases[lockorder[k]].c.sortkey() {
                    lockorder[j] = lockorder[k]
                    j = k
                    continue
                }
                break
            }
            lockorder[j] = o
            i -= 1
        }
    }
    if DEBUG_SELECT {
        {
            let mutable i = 0
            while i + 1 < lockorder.length() {
                if scases[lockorder[i]].c.sortkey() > scases[lockorder[i + 1]].c.sortkey() {
                    print("i=", i, " x=", lockorder[i], " y=", lockorder[i + 1], "\n")
                    throw("select: broken sort")
                }
                i += 1
            }
        }
    }
    sellock(scases, lockorder)
    let mutable sg: &Sudog = nil
    let mutable c: &Hchan = nil
    let mutable k: &Scase = nil
    let mutable sglist: &Sudog = nil
    let mutable sgnext: &Sudog = nil
    let mutable qp: unsafe::Pointer = nil
    let mutable nextp: &&Sudog = nil
    let mutable casi: integer = 0
    let mutable cas: &Scase = nil
    let mutable case_success: boolean = false
    let mutable case_release_time: int64 = -1
    let mutable recv_ok: boolean = false
    for casei in pollorder {
        casi = casei as integer
        cas = &scases[casi]
        c = cas.c
        if casi >= nsends {
            sg = c.sendq.dequeue()
            if sg != nil {
                jump 'recv
            }
            if c.qcount > 0 {
                jump 'bufrecv
            }
            if c.closed != 0 {
                jump 'rclose
            }
        } else {
            if RACEENABLED_inner {
                racereadpc(c.raceaddr(), case_pc(casi), chansendpc)
            }
            if c.closed != 0 {
                jump 'sclose
            }
            sg = c.recvq.dequeue()
            if sg != nil {
                jump 'send
            }
            if c.qcount < c.dataqsiz {
                jump 'bufsend
            }
        }
    }
    if not block {
        selunlock(scases, lockorder)
        casi = -1
        jump 'retc
    }
    if gp.waiting != nil {
        throw("gp.waiting != nil")
    }
    nextp = &gp.waiting
    for casei in lockorder {
        casi = casei as integer
        cas = &scases[casi]
        c = cas.c
        let mutable sg = acquire_sudog()
        sg.g = gp
        sg.is_select = true
        sg.elem.set(cas.elem)
        sg.releasetime = 0
        if t0 != 0 {
            sg.releasetime = -1
        }
        sg.c.set(c)
        *nextp = sg
        nextp = &sg.waitlink
        if casi < nsends {
            c.sendq.enqueue(sg)
        } else {
            c.recvq.enqueue(sg)
        }
        if c.timer != nil {
            block_timer_chan(c)
        }
    }
    gp.param = nil
    gp.parking_on_chan.store(true)
    gopark(selparkcommit, nil, wait_reason, TRACE_BLOCK_SELECT, 1)
    gp.active_stack_chans = false
    sellock(scases, lockorder)
    gp.select_done.store(0)
    sg = gp.param as &Sudog
    gp.param = nil
    casi = -1
    cas = nil
    case_success = false
    sglist = gp.waiting
    {
        let mutable sg1 = gp.waiting
        while sg1 != nil {
            sg1.is_select = false
            sg1.elem.set(nil)
            sg1.c.set(nil)
            sg1 = sg1.waitlink
        }
    }
    gp.waiting = nil
    for casei in lockorder {
        k = &scases[casei]
        if k.c.timer != nil {
            unblock_timer_chan(k.c)
        }
        if sg == sglist {
            casi = casei as integer
            cas = k
            case_success = sglist.success
            if sglist.releasetime > 0 {
                case_release_time = sglist.releasetime
            }
        } else {
            c = k.c
            if casei as integer < nsends {
                c.sendq.dequeue_sudo_g(sglist)
            } else {
                c.recvq.dequeue_sudo_g(sglist)
            }
        }
        sgnext = sglist.waitlink
        sglist.waitlink = nil
        release_sudog(sglist)
        sglist = sgnext
    }
    if cas == nil {
        throw("selectgo: bad wakeup")
    }
    c = cas.c
    if DEBUG_SELECT {
        print("wait-return: cas0=", cas0, " c=", c, " cas=", cas, " send=", casi < nsends, "\n")
    }
    if casi < nsends {
        if not case_success {
            jump 'sclose
        }
    } else {
        recv_ok = case_success
    }
    if RACEENABLED_inner {
        if casi < nsends {
            race_read_object_pc(c.elemtype, cas.elem, case_pc(casi), chansendpc)
        } else if cas.elem != nil {
            race_write_object_pc(c.elemtype, cas.elem, case_pc(casi), chanrecvpc)
        }
    }
    if MSANENABLED {
        if casi < nsends {
            msanread(cas.elem, c.elemtype.size_)
        } else if cas.elem != nil {
            msanwrite(cas.elem, c.elemtype.size_)
        }
    }
    if ASANENABLED {
        if casi < nsends {
            asanread(cas.elem, c.elemtype.size_)
        } else if cas.elem != nil {
            asanwrite(cas.elem, c.elemtype.size_)
        }
    }
    selunlock(scases, lockorder)
    jump 'retc
    label 'bufrecv:
    if RACEENABLED_inner {
        if cas.elem != nil {
            race_write_object_pc(c.elemtype, cas.elem, case_pc(casi), chanrecvpc)
        }
        racenotify(c, c.recvx, nil)
    }
    if MSANENABLED and cas.elem != nil {
        msanwrite(cas.elem, c.elemtype.size_)
    }
    if ASANENABLED and cas.elem != nil {
        asanwrite(cas.elem, c.elemtype.size_)
    }
    recv_ok = true
    qp = chanbuf(c, c.recvx)
    if cas.elem != nil {
        typedmemmove(c.elemtype, cas.elem, qp)
    }
    typedmemclr(c.elemtype, qp)
    c.recvx += 1
    if c.recvx == c.dataqsiz {
        c.recvx = 0
    }
    c.qcount -= 1
    selunlock(scases, lockorder)
    jump 'retc
    label 'bufsend:
    if RACEENABLED_inner {
        racenotify(c, c.sendx, nil)
        race_read_object_pc(c.elemtype, cas.elem, case_pc(casi), chansendpc)
    }
    if MSANENABLED {
        msanread(cas.elem, c.elemtype.size_)
    }
    if ASANENABLED {
        asanread(cas.elem, c.elemtype.size_)
    }
    typedmemmove(c.elemtype, chanbuf(c, c.sendx), cas.elem)
    c.sendx += 1
    if c.sendx == c.dataqsiz {
        c.sendx = 0
    }
    c.qcount += 1
    selunlock(scases, lockorder)
    jump 'retc
    label 'recv:
    recv(c, sg, cas.elem, function() {
        selunlock(scases, lockorder)
    }, 2)
    if DEBUG_SELECT {
        print("syncrecv: cas0=", cas0, " c=", c, "\n")
    }
    recv_ok = true
    jump 'retc
    label 'rclose:
    selunlock(scases, lockorder)
    recv_ok = false
    if cas.elem != nil {
        typedmemclr(c.elemtype, cas.elem)
    }
    if RACEENABLED_inner {
        raceacquire(c.raceaddr())
    }
    jump 'retc
    label 'send:
    if RACEENABLED_inner {
        race_read_object_pc(c.elemtype, cas.elem, case_pc(casi), chansendpc)
    }
    if MSANENABLED {
        msanread(cas.elem, c.elemtype.size_)
    }
    if ASANENABLED {
        asanread(cas.elem, c.elemtype.size_)
    }
    send(c, sg, cas.elem, function() {
        selunlock(scases, lockorder)
    }, 2)
    if DEBUG_SELECT {
        print("syncsend: cas0=", cas0, " c=", c, "\n")
    }
    jump 'retc
    label 'retc:
    if case_release_time > 0 {
        blockevent(case_release_time - t0, 1)
    }
    return (casi, recv_ok)
    label 'sclose:
    selunlock(scases, lockorder)
    panic("send on closed channel" as PlainError)
}

function (c: &Hchan).sortkey() -> uintptr {
    return c as unsafe::Pointer as uintptr
}

// A runtimeSelect is a single case passed to rselect.
// This must match ../reflect/value.go:/runtimeSelect
struct RuntimeSelect {
    dir: SelectDir,
    typ: unsafe::Pointer,
    ch: &Hchan,
    val: unsafe::Pointer,
}

// These values must match ../reflect/value.go:/SelectDir.
type SelectDir = integer

const SELECT_SEND: SelectDir = 1

const SELECT_RECV: SelectDir = 2

const SELECT_DEFAULT: SelectDir = 3

//x:linkname reflect_rselect reflect.rselect
function reflect_rselect(cases: [RuntimeSelect]) -> (integer, boolean) {
    if cases.length() == 0 {
        block()
    }
    let mutable sel = ([Scase])::with_length(cases.length())
    let mutable orig = ([integer])::with_length(cases.length())
    let mutable nsends = 0
    let mutable nrecvs = 0
    let mutable dflt = -1
    for (i, rc) in cases {
        let mutable j: integer = 0
        when rc.dir is {
            SELECT_DEFAULT => {
                dflt = i
                continue
            }
            SELECT_SEND => {
                j = nsends
                nsends += 1
            }
            SELECT_RECV => {
                nrecvs += 1
                j = cases.length() - nrecvs
            }
        }
        sel[j] = Scase { c: rc.ch, elem: rc.val }
        orig[j] = i
    }
    if nsends + nrecvs == 0 {
        return (dflt, false)
    }
    if nsends + nrecvs < cases.length() {
        sel[nsends..].copy_from(sel[cases.length() - nrecvs..])
        orig[nsends..].copy_from(orig[cases.length() - nrecvs..])
    }
    let mutable order = ([uint16])::with_length(2 * (nsends + nrecvs))
    let mutable pc0: &uintptr = nil
    if RACEENABLED_inner {
        let mutable pcs = ([uintptr])::with_length(nsends + nrecvs)
        for i in 0..<pcs.length() {
            selectsetpc(&pcs[i])
        }
        pc0 = &pcs[0]
    }
    let (mutable chosen, recv_ok) = selectgo(&sel[0], &order[0], pc0, nsends, nrecvs, dflt == -1)
    if chosen < 0 {
        chosen = dflt
    } else {
        chosen = orig[chosen]
    }
    return (chosen, recv_ok)
}

function (mutable q: &Waitq).dequeue_sudo_g(mutable sgp: &Sudog) {
    let mutable x = sgp.prev
    let mutable y = sgp.next
    if x != nil {
        if y != nil {
            x.next = y
            y.prev = x
            sgp.next = nil
            sgp.prev = nil
            return
        }
        x.next = nil
        q.last = x
        sgp.prev = nil
        return
    }
    if y != nil {
        y.prev = nil
        q.first = y
        sgp.next = nil
        return
    }
    if q.first == sgp {
        q.first = nil
        q.last = nil
    }
}
