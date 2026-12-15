// Copyright 2020 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
//x:build !goexperiment.staticlockranking

// X 0.0.3 — src/runtime/lockrank_off.x
module runtime

import unsafe as _

const STATIC_LOCK_RANKING = false

// // lockRankStruct is embedded in mutex, but is empty when staticklockranking is
// disabled (the default)
struct LockRankStruct {}

//x:linkname lock_init runtime.lockInit
function lock_init(l: &Mutex_inner, rank: LockRank_inner) {
}

//x:linkname get_lock_rank runtime.getLockRank
function get_lock_rank(l: &Mutex_inner) -> LockRank_inner {
    return 0
}

//x:linkname lock_with_rank runtime.lockWithRank
function lock_with_rank(l: &Mutex_inner, rank: LockRank_inner) {
    lock2(l)
}

//x:linkname acquire_lock_rank_and_m runtime.acquireLockRankAndM
// This function may be called in nosplit context and thus must be nosplit.
//x:nosplit
function acquire_lock_rank_and_m(rank: LockRank_inner) {
    let mutable mp = acquirem_inner()
    mp.locks += MUTEX_M_LOCKS_DELTA
}

//x:linkname unlock_with_rank runtime.unlockWithRank
function unlock_with_rank(l: &Mutex_inner) {
    unlock2(l)
}

//x:linkname release_lock_rank_and_m runtime.releaseLockRankAndM
// This function may be called in nosplit context and thus must be nosplit.
//x:nosplit
function release_lock_rank_and_m(rank: LockRank_inner) {
    let mutable mp = getg_inner().m
    mp.locks -= MUTEX_M_LOCKS_DELTA
    releasem_inner(mp)
}

//x:linkname lock_with_rank_may_acquire runtime.lockWithRankMayAcquire
// This function may be called in nosplit context and thus must be nosplit.
//x:nosplit
function lock_with_rank_may_acquire(l: &Mutex_inner, rank: LockRank_inner) {
}

//x:linkname assert_lock_held runtime.assertLockHeld
//x:nosplit
function assert_lock_held(l: &Mutex_inner) {
}

//x:linkname assert_rank_held runtime.assertRankHeld
//x:nosplit
function assert_rank_held(r: LockRank_inner) {
}

//x:linkname world_stopped runtime.worldStopped
//x:nosplit
function world_stopped() {
}

//x:linkname world_started runtime.worldStarted
//x:nosplit
function world_started() {
}

//x:linkname assert_world_stopped runtime.assertWorldStopped
//x:nosplit
function assert_world_stopped() {
}

//x:linkname assert_world_stopped_or_lock_held runtime.assertWorldStoppedOrLockHeld
//x:nosplit
function assert_world_stopped_or_lock_held(l: &Mutex_inner) {
}
