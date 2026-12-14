// Copyright 2020 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
//go:build goexperiment.staticlockranking

// Translated from go1.27.5 src/runtime/lockrank_on.go
module runtime

import internal.runtime.atomic
import unsafe

const STATIC_LOCK_RANKING = true

//go:linkname world_is_stopped runtime.worldIsStopped
// world_is_stopped is accessed atomically to track world-stops. 1 == world
// stopped.
let mutable world_is_stopped: atomic::Uint32

// LockRankStruct is embedded in mutex
struct LockRankStruct {
    rank: LockRank,
}

//go:linkname lock_init runtime.lockInit
// lockInit(l *mutex, rank int) sets the rank of lock before it is used.
// If there is no clear place to initialize a lock, then the rank of a lock can be
// specified during the lock call itself via lockWithRank(l *mutex, rank int).
function lock_init(mutable l: &Mutex, rank: LockRank) {
    l.rank = rank
}

//go:linkname get_lock_rank runtime.getLockRank
function get_lock_rank(l: &Mutex) -> LockRank {
    return l.rank
}

//go:linkname lock_with_rank runtime.lockWithRank
// lock_with_rank is like lock(l), but allows the caller to specify a lock rank
// when acquiring a non-static lock.
// Note that we need to be careful about stack splits:
// This function is not nosplit, thus it may split at function entry. This may
// introduce a new edge in the lock order, but it is no different from any
// other (nosplit) call before this call (including the call to lock() itself).
// However, we switch to the systemstack to record the lock held to ensure that
// we record an accurate lock ordering. e.g., without systemstack, a stack
// split on entry to lock2() would record stack split locks as taken after l,
// even though l is not actually locked yet.
function lock_with_rank(l: &Mutex, mutable rank: LockRank) {
    if l == &debuglock or l == &paniclk or l == &race_fini_lock {
        lock2(l)
        return
    }
    if rank == 0 {
        rank = lock_rank_leaf_rank
    }
    let mutable gp = getg()
    systemstack(function() {
        let i = gp.m.locks_held_len
        if i >= gp.m.locks_held.length() {
            throw("too many locks held concurrently for rank checking")
        }
        gp.m.locks_held[i].rank = rank
        gp.m.locks_held[i].lock_addr = l as unsafe::Pointer as uintptr
        gp.m.locks_held_len += 1
        if i > 0 {
            check_ranks(gp, gp.m.locks_held[i - 1].rank, rank)
        }
        lock2(l)
    })
}

//go:linkname print_held_locks runtime.printHeldLocks
// nosplit to ensure it can be called in as many contexts as possible.
//go:nosplit
function print_held_locks(gp: &G) {
    if gp.m.locks_held_len == 0 {
        println("<none>")
        return
    }
    for (j, held) in gp.m.locks_held[..<gp.m.locks_held_len] {
        println(j, ":", held.rank.string(), held.rank, gp.m.locks_held[j].lock_addr as unsafe::Pointer)
    }
}

//go:linkname acquire_lock_rank_and_m runtime.acquireLockRankAndM
// acquire_lock_rank_and_m acquires a rank which is not associated with a mutex
// lock. To maintain the invariant that an M which holds lock-like resources
// will have m.locks/mutexMLocksDelta > 0, it also acquires the M and adjusts
// m.locks by mutexMLocksDelta.
// This function may be called in nosplit context and thus must be nosplit.
//go:nosplit
function acquire_lock_rank_and_m(rank: LockRank) {
    let mutable mp = acquirem()
    mp.locks += mutex_m_locks_delta
    let mutable gp = getg()
    systemstack(function() {
        let i = gp.m.locks_held_len
        if i >= gp.m.locks_held.length() {
            throw("too many locks held concurrently for rank checking")
        }
        gp.m.locks_held[i].rank = rank
        gp.m.locks_held[i].lock_addr = 0
        gp.m.locks_held_len += 1
        if i > 0 {
            check_ranks(gp, gp.m.locks_held[i - 1].rank, rank)
        }
    })
}

//go:linkname check_ranks runtime.checkRanks
// check_ranks checks if task g, which has mostly recently acquired a lock
// with rank 'prevRank', can now acquire a lock with rank 'rank'.
//go:systemstack
function check_ranks(gp: &G, prev_rank: LockRank, rank: LockRank) {
    let mutable rank_ok = false
    if rank < prev_rank {
        rank_ok = false
    } else if rank == lock_rank_leaf_rank {
        rank_ok = prev_rank < lock_rank_leaf_rank
    } else {
        let list = lock_partial_order[rank]
        for (_, entry) in list {
            if entry == prev_rank {
                rank_ok = true
                break
            }
        }
    }
    if not rank_ok {
        printlock()
        println(gp.m.procid, " ======")
        print_held_locks(gp)
        throw("lock ordering problem")
    }
}

//go:linkname unlock_with_rank runtime.unlockWithRank
// See comment on lockWithRank regarding stack splitting.
function unlock_with_rank(l: &Mutex) {
    if l == &debuglock or l == &paniclk or l == &race_fini_lock {
        unlock2(l)
        return
    }
    let mutable gp = getg()
    systemstack(function() {
        let mutable found = false
        {
            let mutable i = gp.m.locks_held_len - 1
            while i >= 0 {
                if gp.m.locks_held[i].lock_addr == l as unsafe::Pointer as uintptr {
                    found = true
                    gp.m.locks_held[i..<gp.m.locks_held_len - 1].copy_from(gp.m.locks_held[i + 1..<gp.m.locks_held_len])
                    gp.m.locks_held_len -= 1
                    break
                }
                i -= 1
            }
        }
        if not found {
            println(gp.m.procid, ":", l.rank.string(), l.rank, l)
            throw("unlock without matching lock acquire")
        }
        unlock2(l)
    })
}

//go:linkname release_lock_rank_and_m runtime.releaseLockRankAndM
// release_lock_rank_and_m releases a rank which is not associated with a mutex
// lock. To maintain the invariant that an M with m.locks==0 does not hold any
// lock-like resources, it also releases the M.
// This function may be called in nosplit context and thus must be nosplit.
//go:nosplit
function release_lock_rank_and_m(rank: LockRank) {
    let mutable gp = getg()
    systemstack(function() {
        let mutable found = false
        {
            let mutable i = gp.m.locks_held_len - 1
            while i >= 0 {
                if gp.m.locks_held[i].rank == rank and gp.m.locks_held[i].lock_addr == 0 {
                    found = true
                    gp.m.locks_held[i..<gp.m.locks_held_len - 1].copy_from(gp.m.locks_held[i + 1..<gp.m.locks_held_len])
                    gp.m.locks_held_len -= 1
                    break
                }
                i -= 1
            }
        }
        if not found {
            println(gp.m.procid, ":", rank.string(), rank)
            throw("lockRank release without matching lockRank acquire")
        }
    })
    let mutable mp = getg().m
    mp.locks -= mutex_m_locks_delta
    releasem(mp)
}

//go:linkname lock_with_rank_may_acquire runtime.lockWithRankMayAcquire
// nosplit because it may be called from nosplit contexts.
//go:nosplit
function lock_with_rank_may_acquire(l: &Mutex, rank: LockRank) {
    let mutable gp = getg()
    if gp.m.locks_held_len == 0 {
        return
    }
    systemstack(function() {
        let i = gp.m.locks_held_len
        if i >= gp.m.locks_held.length() {
            throw("too many locks held concurrently for rank checking")
        }
        gp.m.locks_held[i].rank = rank
        gp.m.locks_held[i].lock_addr = l as unsafe::Pointer as uintptr
        gp.m.locks_held_len += 1
        check_ranks(gp, gp.m.locks_held[i - 1].rank, rank)
        gp.m.locks_held_len -= 1
    })
}

//go:linkname check_lock_held runtime.checkLockHeld
// nosplit to ensure it can be called in as many contexts as possible.
//go:nosplit
function check_lock_held(gp: &G, l: &Mutex) -> boolean {
    {
        let mutable i = gp.m.locks_held_len - 1
        while i >= 0 {
            if gp.m.locks_held[i].lock_addr == l as unsafe::Pointer as uintptr {
                return true
            }
            i -= 1
        }
    }
    return false
}

//go:linkname assert_lock_held runtime.assertLockHeld
// assert_lock_held throws if l is not held by the caller.
// nosplit to ensure it can be called in as many contexts as possible.
//go:nosplit
function assert_lock_held(l: &Mutex) {
    let gp = getg()
    let held = check_lock_held(gp, l)
    if held {
        return
    }
    systemstack(function() {
        printlock()
        print("caller requires lock ", l, " (rank ", l.rank.string(), "), holding:\n")
        print_held_locks(gp)
        throw("not holding required lock!")
    })
}

//go:linkname assert_rank_held runtime.assertRankHeld
// assert_rank_held throws if a mutex with rank r is not held by the caller.
// This is less precise than assertLockHeld, but can be used in places where a
// pointer to the exact mutex is not available.
// nosplit to ensure it can be called in as many contexts as possible.
//go:nosplit
function assert_rank_held(r: LockRank) {
    let gp = getg()
    {
        let mutable i = gp.m.locks_held_len - 1
        while i >= 0 {
            if gp.m.locks_held[i].rank == r {
                return
            }
            i -= 1
        }
    }
    systemstack(function() {
        printlock()
        print("caller requires lock with rank ", r.string(), "), holding:\n")
        print_held_locks(gp)
        throw("not holding required lock!")
    })
}

//go:linkname world_stopped runtime.worldStopped
// world_stopped notes that the world is stopped.
// Caller must hold worldsema.
// nosplit to ensure it can be called in as many contexts as possible.
//go:nosplit
function world_stopped() {
    {
        let stopped = world_is_stopped.add(1)
        if stopped != 1 {
            systemstack(function() {
                print("world stop count=", stopped, "\n")
                throw("recursive world stop")
            })
        }
    }
}

//go:linkname world_started runtime.worldStarted
// world_started that the world is starting.
// Caller must hold worldsema.
// nosplit to ensure it can be called in as many contexts as possible.
//go:nosplit
function world_started() {
    {
        let stopped = world_is_stopped.add(-1)
        if stopped != 0 {
            systemstack(function() {
                print("world stop count=", stopped, "\n")
                throw("released non-stopped world stop")
            })
        }
    }
}

//go:linkname check_world_stopped runtime.checkWorldStopped
// nosplit to ensure it can be called in as many contexts as possible.
//go:nosplit
function check_world_stopped() -> boolean {
    let stopped = world_is_stopped.load()
    if stopped > 1 {
        systemstack(function() {
            print("inconsistent world stop count=", stopped, "\n")
            throw("inconsistent world stop count")
        })
    }
    return stopped == 1
}

//go:linkname assert_world_stopped runtime.assertWorldStopped
// assert_world_stopped throws if the world is not stopped. It does not check
// which M stopped the world.
// nosplit to ensure it can be called in as many contexts as possible.
//go:nosplit
function assert_world_stopped() {
    if check_world_stopped() {
        return
    }
    throw("world not stopped")
}

//go:linkname assert_world_stopped_or_lock_held runtime.assertWorldStoppedOrLockHeld
// assert_world_stopped_or_lock_held throws if the world is not stopped and the
// passed lock is not held.
// nosplit to ensure it can be called in as many contexts as possible.
//go:nosplit
function assert_world_stopped_or_lock_held(l: &Mutex) {
    if check_world_stopped() {
        return
    }
    let gp = getg()
    let held = check_lock_held(gp, l)
    if held {
        return
    }
    systemstack(function() {
        printlock()
        print("caller requires world stop or lock ", l, " (rank ", l.rank.string(), "), holding:\n")
        println("<no world stop>")
        print_held_locks(gp)
        throw("no world stop or required lock!")
    })
}
