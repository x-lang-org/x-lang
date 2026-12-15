// Copyright 2024 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
//x:build !wasm

// X 0.0.1 — src/runtime/lock_spinbit.x
module runtime

import internal.goarch
import internal.runtime.atomic
import internal.runtime.gc as gc_pkg
import unsafe

const ACTIVE_SPIN = 4

const ACTIVE_SPIN_CNT = 30

const MUTEX_LOCKED = 0x001

const MUTEX_SLEEPING = 0x002

const MUTEX_SPINNING = 0x100

const MUTEX_STACK_LOCKED = 0x200

const MUTEX_M_MASK = 0x3FF

const MUTEX_M_OFFSET = gc_pkg::MALLOC_HEADER_SIZE

const MUTEX_ACTIVE_SPIN_COUNT = 4

const MUTEX_ACTIVE_SPIN_SIZE = 30

const MUTEX_PASSIVE_SPIN_COUNT = 1

const MUTEX_TAIL_WAKE_PERIOD = 16

// MUTEX_M_LOCKS_DELTA is the change in gp.m.locks for each lock/unlock of a
// mutex. The gp.m.locks field is shared with acquirem/releasem, and with
// other code that needs to disable preemption, which changes its value by
// 1. Using a different delta for mutex in particular lets us notice when
// the M is releasing its last mutex (so it can safely acquire another
// mutex, for profiling), even if the M has preemption disabled for other
// reasons.
const MUTEX_M_LOCKS_DELTA = 16

//x:nosplit
function key8(p: &uintptr) -> &uint8 {
    if goarch::BIG_ENDIAN {
        return &(p as unsafe::Pointer as &[uint8; 8])[goarch::PTR_SIZE / 1 - 1]
    }
    return &(p as unsafe::Pointer as &[uint8; 8])[0]
}

// MWaitList is part of the M struct, and holds the list of Ms that are waiting
// for a particular runtime.mutex.
// When an M is unable to immediately obtain a lock, it adds itself to the list
// of Ms waiting for the lock. It does that via this struct's next field,
// forming a singly-linked list with the mutex's key field pointing to the head
// of the list.
struct MWaitList {
    next: Muintptr,
    start_ticks: int64,
}

//x:linkname lock_verify_m_size runtime.lockVerifyMSize
// lock_verify_m_size confirms that we can recreate the low bits of the M pointer.
function lock_verify_m_size() {
    let size = roundupsize(unsafe::sizeof(MPadded {}), false) + gc_pkg::MALLOC_HEADER_SIZE
    if size & MUTEX_M_MASK != 0 {
        print("M structure uses sizeclass ", size, "/", size as hex, " bytes; ", "incompatible with mutex flag mask ", MUTEX_M_MASK as hex, "\n")
        throw("runtime.m memory alignment too small for spinbit mutex")
    }
}

//x:linkname mutex_wait_list_head runtime.mutexWaitListHead
// mutex_wait_list_head recovers a full muintptr that was missing its low bits.
// With the exception of the static m0 value, it requires allocating runtime.m
// values in a size class with a particular minimum alignment. The 2048-byte
// size class allows recovering the full muintptr value even after overwriting
// the low 11 bits with flags. We can use those 11 bits as 3 flags and an
// atomically-swapped byte.
//x:nosplit
function mutex_wait_list_head(v: uintptr) -> Muintptr {
    {
        let high_bits = v & ~(MUTEX_M_MASK as uintptr)
        if high_bits == 0 {
            return 0
        } else {
            {
                let m0bits = (&m0) as unsafe::Pointer as Muintptr
                if high_bits == (m0bits as uintptr) & ~(MUTEX_M_MASK as uintptr) {
                    return m0bits
                } else {
                    return (high_bits + MUTEX_M_OFFSET) as Muintptr
                }
            }
        }
    }
}

//x:linkname mutex_prefer_low_latency runtime.mutexPreferLowLatency
// mutex_prefer_low_latency reports if this mutex prefers low latency at the risk
// of performance collapse. If so, we can allow all waiting threads to spin on
// the state word rather than go to sleep.
// TODO: We could have the waiting Ms each spin on their own private cache line,
// especially if we can put a bound on the on-CPU time that would consume.
// TODO: If there's a small set of mutex values with special requirements, they
// could make use of a more specialized lock2/unlock2 implementation. Otherwise,
// we're constrained to what we can fit within a single uintptr with no
// additional storage on the M for each lock held.
//x:nosplit
function mutex_prefer_low_latency(l: &Mutex_inner) -> boolean {
    when l is {
        &sched.lock => {
            return true
        }
        _ => {
            return false
        }
    }
}

//x:linkname mutex_contended_inner runtime.mutexContended
function mutex_contended_inner(mutable l: &Mutex_inner) -> boolean {
    return atomic::loaduintptr(&l.key) & ~(MUTEX_M_MASK as uintptr) != 0
}

//x:linkname lock_inner runtime.lock
function lock_inner(l: &Mutex_inner) {
    lock_with_rank(l, get_lock_rank(l))
}

function lock2(mutable l: &Mutex_inner) {
    let mutable gp = getg_inner()
    if gp.m.locks < 0 {
        throw("runtime·lock: lock count")
    }
    gp.m.locks += MUTEX_M_LOCKS_DELTA
    let k8 = key8(&l.key)
    let v8 = atomic::xchg8(k8, MUTEX_LOCKED)
    if v8 & MUTEX_LOCKED == 0 {
        if v8 & MUTEX_SLEEPING != 0 {
            atomic::or8(k8, MUTEX_SLEEPING)
        }
        return
    }
    semacreate(gp.m)
    let mutable start_time: int64 = 0
    let mutable spin = 0
    if num_cpu_startup > 1 {
        spin = MUTEX_ACTIVE_SPIN_COUNT
    }
    let mutable we_spin: boolean = false
    let mutable at_tail: boolean = false
    let mutable have_timers: boolean = false
    let mutable v = atomic::loaduintptr(&l.key)
    label 'try_acquire:
    let mutable i = 0
    loop {
        if v & MUTEX_LOCKED == 0 {
            if we_spin {
                let mutable next = (v & ~(MUTEX_SPINNING as uintptr)) | MUTEX_SLEEPING | MUTEX_LOCKED
                if next & ~(MUTEX_M_MASK as uintptr) == 0 {
                    next = next & ~(MUTEX_SLEEPING as uintptr)
                }
                if atomic::casuintptr(&l.key, v, next) {
                    gp.m.m_lock_profile.end(start_time)
                    return
                }
            } else {
                let prev8 = atomic::xchg8(k8, MUTEX_LOCKED | MUTEX_SLEEPING)
                if prev8 & MUTEX_LOCKED == 0 {
                    gp.m.m_lock_profile.end(start_time)
                    return
                }
            }
            v = atomic::loaduintptr(&l.key)
            i += 1
            continue 'try_acquire
        }
        if not we_spin and v & MUTEX_SPINNING == 0 and atomic::casuintptr(&l.key, v, v | MUTEX_SPINNING) {
            v |= MUTEX_SPINNING
            we_spin = true
        }
        if we_spin or at_tail or mutex_prefer_low_latency(l) {
            if i < spin {
                procyield(MUTEX_ACTIVE_SPIN_SIZE)
                v = atomic::loaduintptr(&l.key)
                i += 1
                continue 'try_acquire
            } else if i < spin + MUTEX_PASSIVE_SPIN_COUNT {
                osyield()
                v = atomic::loaduintptr(&l.key)
                i += 1
                continue 'try_acquire
            }
        }
        if v & MUTEX_LOCKED == 0 {
            throw("runtime·lock: sleeping while lock is available")
        }
        if not have_timers {
            gp.m.m_wait_list.start_ticks = cputicks_inner()
            start_time = gp.m.m_lock_profile.start()
            have_timers = true
        }
        gp.m.m_wait_list.next = mutex_wait_list_head(v)
        let mutable next = ((gp.m as unsafe::Pointer as uintptr) & ~(MUTEX_M_MASK as uintptr)) | (v & MUTEX_M_MASK) | MUTEX_SLEEPING
        if we_spin {
            next = next & ~(MUTEX_SPINNING as uintptr)
        }
        if atomic::casuintptr(&l.key, v, next) {
            we_spin = false
            semasleep(-1)
            at_tail = gp.m.m_wait_list.next == 0
            i = 0
        }
        gp.m.m_wait_list.next = 0
        v = atomic::loaduintptr(&l.key)
        i += 1
    }
}

//x:linkname unlock_inner runtime.unlock
function unlock_inner(l: &Mutex_inner) {
    unlock_with_rank(l)
}

// We might not be holding a p in this code.
//x:nowritebarrier
function unlock2(mutable l: &Mutex_inner) {
    let mutable gp = getg_inner()
    let mutable prev8: uint8 = 0
    let mutable have_stack_lock: boolean = false
    let mutable end_ticks: int64 = 0
    if not mutex_sample_contention() {
        prev8 = atomic::xchg8(key8(&l.key), 0)
    } else {
        let mutable v = atomic::loaduintptr(&l.key)
        loop {
            if v & ~(MUTEX_M_MASK as uintptr) == 0 or v & MUTEX_STACK_LOCKED != 0 {
                prev8 = atomic::xchg8(key8(&l.key), 0)
                end_ticks = 0
                break
            }
            if end_ticks == 0 {
                end_ticks = cputicks_inner()
            }
            let next = (v | MUTEX_STACK_LOCKED) & ~((MUTEX_LOCKED | MUTEX_SLEEPING) as uintptr)
            if atomic::casuintptr(&l.key, v, next) {
                have_stack_lock = true
                prev8 = v as uint8
                prev8 |= MUTEX_SLEEPING
                break
            }
            v = atomic::loaduintptr(&l.key)
        }
    }
    if prev8 & MUTEX_LOCKED == 0 {
        throw("unlock of unlocked lock")
    }
    if prev8 & MUTEX_SLEEPING != 0 {
        unlock2_wake(l, have_stack_lock, end_ticks)
    }
    gp.m.m_lock_profile.store()
    gp.m.locks -= MUTEX_M_LOCKS_DELTA
    if gp.m.locks < 0 {
        throw("runtime·unlock: lock count")
    }
    if gp.m.locks == 0 and gp.preempt {
        gp.stackguard0 = STACK_PREEMPT
    }
}

//x:linkname mutex_sample_contention runtime.mutexSampleContention
// mutex_sample_contention returns whether the current mutex operation should
// report any contention it discovers.
function mutex_sample_contention() -> boolean {
    let rate = atomic::load64(&mutexprofilerate)
    return rate > 0 and cheaprandu64() % rate == 0
}

//x:linkname unlock2_wake runtime.unlock2Wake
// unlock2_wake updates the list of Ms waiting on l, waking an M if necessary.
//x:nowritebarrier
function unlock2_wake(mutable l: &Mutex_inner, have_stack_lock: boolean, end_ticks: int64) {
    let mutable v = atomic::loaduintptr(&l.key)
    let anti_starve = cheaprandn(MUTEX_TAIL_WAKE_PERIOD) == 0
    if have_stack_lock {
        jump 'use_stack_lock
    }
    if not (anti_starve or v & MUTEX_SPINNING == 0 or mutex_prefer_low_latency(l)) {
        return
    }
    loop {
        if v & ~(MUTEX_M_MASK as uintptr) == 0 or v & MUTEX_STACK_LOCKED != 0 {
            return
        }
        let next = v | MUTEX_STACK_LOCKED
        if atomic::casuintptr(&l.key, v, next) {
            break
        }
        v = atomic::loaduintptr(&l.key)
    }
    label 'use_stack_lock:
    if end_ticks != 0 {
        let mutable head = mutex_wait_list_head(v).ptr()
        {
            let mutable node = head
            let mutable n = 0
            loop {
                n += 1
                let next = node.m_wait_list.next.ptr()
                if next == nil {
                    let cycles = (end_ticks - head.m_wait_list.start_ticks + (end_ticks - node.m_wait_list.start_ticks)) / 2
                    node.m_wait_list.start_ticks = end_ticks
                    head.m_wait_list.start_ticks = end_ticks
                    getg_inner().m.m_lock_profile.record_unlock(cycles * (n as int64))
                    break
                }
                node = next
            }
        }
    }
    let mutable committed: &M_inner = nil
    loop {
        let mutable head_m = v & ~(MUTEX_M_MASK as uintptr)
        let flags = v & (MUTEX_M_MASK & ~MUTEX_STACK_LOCKED)
        let mp = mutex_wait_list_head(v).ptr()
        let mutable wakem = committed
        if committed == nil {
            if v & MUTEX_SPINNING == 0 or mutex_prefer_low_latency(l) {
                wakem = mp
            }
            if anti_starve {
                wakem = mp
                let mutable prev = mp
                loop {
                    let next = wakem.m_wait_list.next.ptr()
                    if next == nil {
                        break
                    }
                    (prev, wakem) = (wakem, next)
                }
                if wakem != mp {
                    committed = wakem
                    prev.m_wait_list.next = wakem.m_wait_list.next
                    prev.m_wait_list.start_ticks = wakem.m_wait_list.start_ticks
                }
            }
        }
        if wakem == mp {
            head_m = (mp.m_wait_list.next as uintptr) & ~(MUTEX_M_MASK as uintptr)
        }
        let next = head_m | flags
        if atomic::casuintptr(&l.key, v, next) {
            if wakem != nil {
                semawakeup(wakem)
            }
            return
        }
        v = atomic::loaduintptr(&l.key)
    }
}
