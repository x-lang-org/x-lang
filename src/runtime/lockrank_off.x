// Copyright 2020 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
//go:build !goexperiment.staticlockranking

// Translated from go1.27.5 src/runtime/lockrank_off.go
module runtime

import unsafe as _

const STATIC_LOCK_RANKING = false

// // lockRankStruct is embedded in mutex, but is empty when staticklockranking is
// disabled (the default)
struct LockRankStruct {}

//go:linkname lock_init runtime.lockInit
function lock_init(l: &Mutex, rank: LockRank) {
}

//go:linkname get_lock_rank runtime.getLockRank
function get_lock_rank(l: &Mutex) -> LockRank {
    return 0
}

//go:linkname lock_with_rank runtime.lockWithRank
function lock_with_rank(l: &Mutex, rank: LockRank) {
    lock2(l)
}

//go:linkname acquire_lock_rank_and_m runtime.acquireLockRankAndM
// This function may be called in nosplit context and thus must be nosplit.
//go:nosplit
function acquire_lock_rank_and_m(rank: LockRank) {
    let mutable mp = acquirem()
    mp.locks += MUTEX_M_LOCKS_DELTA
}

//go:linkname unlock_with_rank runtime.unlockWithRank
function unlock_with_rank(l: &Mutex) {
    unlock2(l)
}

//go:linkname release_lock_rank_and_m runtime.releaseLockRankAndM
// This function may be called in nosplit context and thus must be nosplit.
//go:nosplit
function release_lock_rank_and_m(rank: LockRank) {
    let mutable mp = getg().m
    mp.locks -= MUTEX_M_LOCKS_DELTA
    releasem(mp)
}

//go:linkname lock_with_rank_may_acquire runtime.lockWithRankMayAcquire
// This function may be called in nosplit context and thus must be nosplit.
//go:nosplit
function lock_with_rank_may_acquire(l: &Mutex, rank: LockRank) {
}

//go:linkname assert_lock_held runtime.assertLockHeld
//go:nosplit
function assert_lock_held(l: &Mutex) {
}

//go:linkname assert_rank_held runtime.assertRankHeld
//go:nosplit
function assert_rank_held(r: LockRank) {
}

//go:linkname world_stopped runtime.worldStopped
//go:nosplit
function world_stopped() {
}

//go:linkname world_started runtime.worldStarted
//go:nosplit
function world_started() {
}

//go:linkname assert_world_stopped runtime.assertWorldStopped
//go:nosplit
function assert_world_stopped() {
}

//go:linkname assert_world_stopped_or_lock_held runtime.assertWorldStoppedOrLockHeld
//go:nosplit
function assert_world_stopped_or_lock_held(l: &Mutex) {
}
