// Copyright 2009 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// Semaphore implementation exposed to Go.
// Intended use is provide a sleep and wakeup
// primitive that can be used in the contended case
// of other synchronization primitives.
// Thus it targets the same goal as Linux's futex,
// but it has much simpler semantics.
//
// That is, don't think of these as semaphores.
// Think of them as a way to implement sleep and wakeup
// such that every sleep is paired with a single wakeup,
// even if, due to races, the wakeup happens before the sleep.
//
// See Mullender and Cox, ``Semaphores in Plan 9,''
// https://swtch.com/semaphore.pdf

// X 0.0.3 — src/runtime/sema.x
module runtime

import internal.cpu
import internal.runtime.atomic
import unsafe

// A semaRoot holds a balanced tree of sudog with distinct addresses (s.elem).
// Each of those sudog may in turn point (through s.waitlink) to a list
// of other sudogs waiting on the same address.
// The operations on the inner lists of sudogs with the same address
// are all O(1). The scanning of the top-level semaRoot list is O(log n),
// where n is the number of distinct addresses with tasks blocked
// on them that hash to the given semaRoot.
// See golang.org/issue/17953 for a program that worked badly
// before we introduced the second level of list, and
// BenchmarkSemTable/OneAddrCollision/* for a benchmark that exercises this.
struct SemaRoot {
    lock: Mutex_inner,
    treap: &Sudog,
    nwait: atomic::Uint32,
}

let mutable semtable: SemTable_inner

// Prime to not correlate with any user patterns.
const SEM_TAB_SIZE = 251

type SemTable_inner = [struct { root: SemaRoot, pad: [byte; cpu::CACHE_LINE_PAD_SIZE - unsafe::sizeof(SemaRoot {})] }; SEM_TAB_SIZE]

function (mutable t: &SemTable_inner).root_for(addr: &uint32) -> &SemaRoot {
    return &t[((addr as unsafe::Pointer as uintptr) >> 3) % SEM_TAB_SIZE].root
}

// sync_runtime_semacquire should be an internal detail,
// but widely used packages access it using linkname.
// Notable members of the hall of shame include:
// - gvisor.dev/gvisor
// - github.com/sagernet/gvisor
// Do not remove or change the type signature.
// See go.dev/issue/67401.
//x:linkname sync_runtime_semacquire sync.runtime_Semacquire
function sync_runtime_semacquire(addr: &uint32) {
    semacquire1(addr, false, SEMA_BLOCK_PROFILE, 0, WAIT_REASON_SEMACQUIRE)
}

//x:linkname poll_runtime_semacquire internal/poll.runtime_Semacquire
function poll_runtime_semacquire(addr: &uint32) {
    semacquire1(addr, false, SEMA_BLOCK_PROFILE, 0, WAIT_REASON_SEMACQUIRE)
}

// sync_runtime_semrelease should be an internal detail,
// but widely used packages access it using linkname.
// Notable members of the hall of shame include:
// - gvisor.dev/gvisor
// - github.com/sagernet/gvisor
// Do not remove or change the type signature.
// See go.dev/issue/67401.
//x:linkname sync_runtime_semrelease sync.runtime_Semrelease
function sync_runtime_semrelease(addr: &uint32, handoff: boolean, skipframes: integer) {
    semrelease1_inner(addr, handoff, skipframes)
}

//x:linkname internal_sync_runtime_semacquire_mutex internal/sync.runtime_SemacquireMutex
function internal_sync_runtime_semacquire_mutex(addr: &uint32, lifo: boolean, skipframes: integer) {
    semacquire1(addr, lifo, SEMA_BLOCK_PROFILE | SEMA_MUTEX_PROFILE, skipframes, WAIT_REASON_SYNC_MUTEX_LOCK)
}

//x:linkname sync_runtime_semacquire_rw_mutex_r sync.runtime_SemacquireRWMutexR
function sync_runtime_semacquire_rw_mutex_r(addr: &uint32, lifo: boolean, skipframes: integer) {
    semacquire1(addr, lifo, SEMA_BLOCK_PROFILE | SEMA_MUTEX_PROFILE, skipframes, WAIT_REASON_SYNC_RW_MUTEX_R_LOCK)
}

//x:linkname sync_runtime_semacquire_rw_mutex sync.runtime_SemacquireRWMutex
function sync_runtime_semacquire_rw_mutex(addr: &uint32, lifo: boolean, skipframes: integer) {
    semacquire1(addr, lifo, SEMA_BLOCK_PROFILE | SEMA_MUTEX_PROFILE, skipframes, WAIT_REASON_SYNC_RW_MUTEX_LOCK)
}

//x:linkname sync_runtime_semacquire_wait_group sync.runtime_SemacquireWaitGroup
function sync_runtime_semacquire_wait_group(addr: &uint32, synctest_durable: boolean) {
    let mutable reason = WAIT_REASON_SYNC_WAIT_GROUP_WAIT
    if synctest_durable {
        reason = WAIT_REASON_SYNCTEST_WAIT_GROUP_WAIT
    }
    semacquire1(addr, false, SEMA_BLOCK_PROFILE, 0, reason)
}

//x:linkname poll_runtime_semrelease internal/poll.runtime_Semrelease
function poll_runtime_semrelease(addr: &uint32) {
    semrelease(addr)
}

//x:linkname internal_sync_runtime_semrelease internal/sync.runtime_Semrelease
function internal_sync_runtime_semrelease(addr: &uint32, handoff: boolean, skipframes: integer) {
    semrelease1_inner(addr, handoff, skipframes)
}

//x:linkname ready_with_time runtime.readyWithTime
function ready_with_time(mutable s: &Sudog, traceskip: integer) {
    if s.releasetime != 0 {
        s.releasetime = cputicks_inner()
    }
    goready(s.g, traceskip)
}

type SemaProfileFlags = integer

const SEMA_BLOCK_PROFILE: SemaProfileFlags = 1

const SEMA_MUTEX_PROFILE: SemaProfileFlags = 2

//x:linkname semacquire_inner runtime.semacquire
// Called from runtime.
function semacquire_inner(addr: &uint32) {
    semacquire1(addr, false, 0, 0, WAIT_REASON_SEMACQUIRE)
}

function semacquire1(addr: &uint32, lifo: boolean, profile: SemaProfileFlags, skipframes: integer, reason: WaitReason) {
    let gp = getg_inner()
    if gp != gp.m.curg {
        throw("semacquire not on the G stack")
    }
    if cansemacquire(addr) {
        return
    }
    let mutable s = acquire_sudog()
    let mutable root = semtable.root_for(addr)
    let mutable t0 = 0 as int64
    s.releasetime = 0
    s.acquiretime = 0
    s.ticket = 0
    if profile & SEMA_BLOCK_PROFILE != 0 and blockprofilerate > 0 {
        t0 = cputicks_inner()
        s.releasetime = -1
    }
    if profile & SEMA_MUTEX_PROFILE != 0 and mutexprofilerate > 0 {
        if t0 == 0 {
            t0 = cputicks_inner()
        }
        s.acquiretime = t0
    }
    loop {
        lock_with_rank(&root.lock, LOCK_RANK_ROOT)
        root.nwait.add(1)
        if cansemacquire(addr) {
            root.nwait.add(-1)
            unlock_inner(&root.lock)
            break
        }
        root.queue(addr, s, lifo)
        goparkunlock(&root.lock, reason, TRACE_BLOCK_SYNC, 4 + skipframes)
        if s.ticket != 0 or cansemacquire(addr) {
            break
        }
    }
    if s.releasetime > 0 {
        blockevent(s.releasetime - t0, 3 + skipframes)
    }
    release_sudog(s)
}

function semrelease(addr: &uint32) {
    semrelease1_inner(addr, false, 0)
}

//x:linkname semrelease1_inner runtime.semrelease1
function semrelease1_inner(addr: &uint32, handoff: boolean, skipframes: integer) {
    let mutable root = semtable.root_for(addr)
    atomic::xadd(addr, 1)
    if root.nwait.load() == 0 {
        return
    }
    lock_with_rank(&root.lock, LOCK_RANK_ROOT)
    if root.nwait.load() == 0 {
        unlock_inner(&root.lock)
        return
    }
    let (mutable s, t0, tailtime) = root.dequeue(addr)
    if s != nil {
        root.nwait.add(-1)
    }
    unlock_inner(&root.lock)
    if s != nil {
        let acquiretime = s.acquiretime
        if acquiretime != 0 {
            let dt0 = t0 - acquiretime
            let mutable dt = dt0
            if s.waiters != 0 {
                let dtail = t0 - tailtime
                dt += (dtail + dt0) / 2 * (s.waiters as int64)
            }
            mutexevent(dt, 3 + skipframes)
        }
        if s.ticket != 0 {
            throw("corrupted semaphore ticket")
        }
        if handoff and cansemacquire(addr) {
            s.ticket = 1
        }
        ready_with_time(s, 5 + skipframes)
        if s.ticket == 1 and getg_inner().m.locks == 0 and getg_inner() != getg_inner().m.g0 {
            goyield()
        }
    }
}

function cansemacquire(addr: &uint32) -> boolean {
    loop {
        let v = atomic::load(addr)
        if v == 0 {
            return false
        }
        if atomic::cas(addr, v, v - 1) {
            return true
        }
    }
}

// SemaRoot.queue adds s to the blocked tasks in semaRoot.
function (mutable root: &SemaRoot).queue(addr: &uint32, mutable s: &Sudog, lifo: boolean) {
    s.g = getg_inner()
    s.elem.set(addr as unsafe::Pointer)
    s.g.waiting = s
    s.next = nil
    s.prev = nil
    s.waiters = 0
    let mutable last: &Sudog = nil
    let mutable pt = &root.treap
    {
        let mutable t = *pt
        while t != nil {
            if addr as unsafe::Pointer as uintptr == t.elem.uintptr() {
                if lifo {
                    *pt = s
                    s.ticket = t.ticket
                    s.acquiretime = t.acquiretime
                    s.parent = t.parent
                    s.prev = t.prev
                    s.next = t.next
                    if s.prev != nil {
                        s.prev.parent = s
                    }
                    if s.next != nil {
                        s.next.parent = s
                    }
                    s.waitlink = t
                    s.waittail = t.waittail
                    if s.waittail == nil {
                        s.waittail = t
                    }
                    s.waiters = t.waiters
                    if s.waiters + 1 != 0 {
                        s.waiters += 1
                    }
                    t.parent = nil
                    t.prev = nil
                    t.next = nil
                    t.waittail = nil
                } else {
                    if t.waittail == nil {
                        t.waitlink = s
                    } else {
                        t.waittail.waitlink = s
                    }
                    t.waittail = s
                    s.waitlink = nil
                    if t.waiters + 1 != 0 {
                        t.waiters += 1
                    }
                }
                return
            }
            last = t
            if addr as unsafe::Pointer as uintptr < t.elem.uintptr() {
                pt = &t.prev
            } else {
                pt = &t.next
            }
            t = *pt
        }
    }
    s.ticket = cheaprand_inner() | 1
    s.parent = last
    *pt = s
    while s.parent != nil and s.parent.ticket > s.ticket {
        if s.parent.prev == s {
            root.rotate_right(s.parent)
        } else {
            if s.parent.next != s {
                panic("semaRoot queue")
            }
            root.rotate_left(s.parent)
        }
    }
}

// SemaRoot.dequeue searches for and finds the first task
// in semaRoot blocked on addr.
// If the sudog was being profiled, dequeue returns the time
// at which it was woken up as now. Otherwise now is 0.
// If there are additional entries in the wait list, dequeue
// returns tailtime set to the last entry's acquiretime.
// Otherwise tailtime is found.acquiretime.
function (mutable root: &SemaRoot).dequeue(addr: &uint32) -> (&Sudog, int64, int64) {
    let mutable now: int64 = 0
    let mutable tailtime: int64 = 0
    let mutable ps = &root.treap
    let mutable s = *ps
    while s != nil {
        if addr as unsafe::Pointer as uintptr == s.elem.uintptr() {
            jump 'found
        }
        if addr as unsafe::Pointer as uintptr < s.elem.uintptr() {
            ps = &s.prev
        } else {
            ps = &s.next
        }
        s = *ps
    }
    return (nil, 0, 0)
    label 'found:
    now = 0 as int64
    if s.acquiretime != 0 {
        now = cputicks_inner()
    }
    {
        let mutable t = s.waitlink
        if t != nil {
            *ps = t
            t.ticket = s.ticket
            t.parent = s.parent
            t.prev = s.prev
            if t.prev != nil {
                t.prev.parent = t
            }
            t.next = s.next
            if t.next != nil {
                t.next.parent = t
            }
            if t.waitlink != nil {
                t.waittail = s.waittail
            } else {
                t.waittail = nil
            }
            t.waiters = s.waiters
            if t.waiters > 1 {
                t.waiters -= 1
            }
            t.acquiretime = now
            tailtime = s.waittail.acquiretime
            s.waittail.acquiretime = now
            s.waitlink = nil
            s.waittail = nil
        } else {
            while s.next != nil or s.prev != nil {
                if s.next == nil or (s.prev != nil and s.prev.ticket < s.next.ticket) {
                    root.rotate_right(s)
                } else {
                    root.rotate_left(s)
                }
            }
            if s.parent != nil {
                if s.parent.prev == s {
                    s.parent.prev = nil
                } else {
                    s.parent.next = nil
                }
            } else {
                root.treap = nil
            }
            tailtime = s.acquiretime
        }
    }
    s.g.waiting = nil
    s.parent = nil
    s.elem.set(nil)
    s.next = nil
    s.prev = nil
    s.ticket = 0
    return (s, now, tailtime)
}

// SemaRoot.rotate_left rotates the tree rooted at node x.
// turning (x a (y b c)) into (y (x a b) c).
function (mutable root: &SemaRoot).rotate_left(mutable x: &Sudog) {
    let mutable p = x.parent
    let mutable y = x.next
    let mutable b = y.prev
    y.prev = x
    x.parent = y
    x.next = b
    if b != nil {
        b.parent = x
    }
    y.parent = p
    if p == nil {
        root.treap = y
    } else if p.prev == x {
        p.prev = y
    } else {
        if p.next != x {
            throw("semaRoot rotateLeft")
        }
        p.next = y
    }
}

// SemaRoot.rotate_right rotates the tree rooted at node y.
// turning (y (x a b) c) into (x a (y b c)).
function (mutable root: &SemaRoot).rotate_right(mutable y: &Sudog) {
    let mutable p = y.parent
    let mutable x = y.prev
    let mutable b = x.next
    x.next = y
    y.parent = x
    y.prev = b
    if b != nil {
        b.parent = y
    }
    x.parent = p
    if p == nil {
        root.treap = x
    } else if p.prev == y {
        p.prev = x
    } else {
        if p.next != y {
            throw("semaRoot rotateRight")
        }
        p.next = x
    }
}

// NotifyList is a ticket-based notification list used to implement sync.Cond.
// It must be kept in sync with the sync package.
struct NotifyList {
    wait: atomic::Uint32,
    notify: uint32,
    lock: Mutex_inner,
    head: &Sudog,
    tail: &Sudog,
}

// less checks if a < b, considering a & b running counts that may overflow the
// 32-bit range, and that their "unwrapped" difference is always less than 2^31.
function less(a: uint32, b: uint32) -> boolean {
    return (a - b) as int32 < 0
}

// notify_list_add adds the caller to a notify list such that it can receive
// notifications. The caller must eventually call notifyListWait to wait for
// such a notification, passing the returned ticket number.
//x:linkname notify_list_add sync.runtime_notifyListAdd
function notify_list_add(mutable l: &NotifyList) -> uint32 {
    return l.wait.add(1) - 1
}

// notify_list_wait waits for a notification. If one has been sent since
// notifyListAdd was called, it returns immediately. Otherwise, it blocks.
//x:linkname notify_list_wait sync.runtime_notifyListWait
function notify_list_wait(mutable l: &NotifyList, t: uint32) {
    lock_with_rank(&l.lock, LOCK_RANK_NOTIFY_LIST)
    if less(t, l.notify) {
        unlock_inner(&l.lock)
        return
    }
    let mutable s = acquire_sudog()
    s.g = getg_inner()
    s.elem.set(l as unsafe::Pointer)
    s.g.waiting = s
    s.ticket = t
    s.releasetime = 0
    let mutable t0 = 0 as int64
    if blockprofilerate > 0 {
        t0 = cputicks_inner()
        s.releasetime = -1
    }
    if l.tail == nil {
        l.head = s
    } else {
        l.tail.next = s
    }
    l.tail = s
    goparkunlock(&l.lock, WAIT_REASON_SYNC_COND_WAIT, TRACE_BLOCK_COND_WAIT, 3)
    if t0 != 0 {
        blockevent(s.releasetime - t0, 2)
    }
    s.g.waiting = nil
    s.elem.set(nil)
    release_sudog(s)
}

// notify_list_notify_all notifies all entries in the list.
//x:linkname notify_list_notify_all sync.runtime_notifyListNotifyAll
function notify_list_notify_all(mutable l: &NotifyList) {
    if l.wait.load() == atomic::load(&l.notify) {
        return
    }
    lock_with_rank(&l.lock, LOCK_RANK_NOTIFY_LIST)
    let mutable s = l.head
    l.head = nil
    l.tail = nil
    atomic::store(&l.notify, l.wait.load())
    unlock_inner(&l.lock)
    while s != nil {
        let next = s.next
        s.next = nil
        if s.g.bubble != nil and getg_inner().bubble != s.g.bubble {
            println("semaphore wake of synctest goroutine", s.g.goid, "from outside bubble")
            fatal("semaphore wake of synctest goroutine from outside bubble")
        }
        ready_with_time(s, 4)
        s = next
    }
}

// notify_list_notify_one notifies one entry in the list.
//x:linkname notify_list_notify_one sync.runtime_notifyListNotifyOne
function notify_list_notify_one(mutable l: &NotifyList) {
    if l.wait.load() == atomic::load(&l.notify) {
        return
    }
    lock_with_rank(&l.lock, LOCK_RANK_NOTIFY_LIST)
    let t = l.notify
    if t == l.wait.load() {
        unlock_inner(&l.lock)
        return
    }
    atomic::store(&l.notify, t + 1)
    {
        let mutable p = nil as &Sudog
        let mutable s = l.head
        while s != nil {
            if s.ticket == t {
                let n = s.next
                if p != nil {
                    p.next = n
                } else {
                    l.head = n
                }
                if n == nil {
                    l.tail = p
                }
                unlock_inner(&l.lock)
                s.next = nil
                if s.g.bubble != nil and getg_inner().bubble != s.g.bubble {
                    println("semaphore wake of synctest goroutine", s.g.goid, "from outside bubble")
                    fatal("semaphore wake of synctest goroutine from outside bubble")
                }
                ready_with_time(s, 4)
                return
            }
            (p, s) = (s, s.next)
        }
    }
    unlock_inner(&l.lock)
}

//x:linkname notify_list_check sync.runtime_notifyListCheck
function notify_list_check(sz: uintptr) {
    if sz != unsafe::sizeof(NotifyList {}) {
        print("runtime: bad notifyList size - sync=", sz, " runtime=", unsafe::sizeof(NotifyList {}), "\n")
        throw("bad notifyList size")
    }
}

//x:linkname internal_sync_nanotime internal/sync.runtime_nanotime
function internal_sync_nanotime() -> int64 {
    return nanotime_inner()
}
