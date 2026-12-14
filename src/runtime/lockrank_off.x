// Copyright 2020 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
//go:build !goexperiment.staticlockranking

// Translated from go1.27.5 src/runtime/lockrank_off.go
module runtime

const STATIC_LOCK_RANKING = false

// // lockRankStruct is embedded in mutex, but is empty when staticklockranking is
// disabled (the default)
struct LockRankStruct {}

function lock_init(l: &Mutex, rank: LockRank) {
}

function get_lock_rank(l: &Mutex) -> LockRank {
    return 0
}

function lock_with_rank(l: &Mutex, rank: LockRank) {
    lock2(l)
}

// This function may be called in nosplit context and thus must be nosplit.
//go:nosplit
function acquire_lock_rank_and_m(rank: LockRank) {
    let mutable mp = acquirem()
    mp.locks += MUTEX_M_LOCKS_DELTA
}

function unlock_with_rank(l: &Mutex) {
    unlock2(l)
}

// This function may be called in nosplit context and thus must be nosplit.
//go:nosplit
function release_lock_rank_and_m(rank: LockRank) {
    let mutable mp = getg().m
    mp.locks -= MUTEX_M_LOCKS_DELTA
    releasem(mp)
}

// This function may be called in nosplit context and thus must be nosplit.
//go:nosplit
function lock_with_rank_may_acquire(l: &Mutex, rank: LockRank) {
}

//go:nosplit
function assert_lock_held(l: &Mutex) {
}

//go:nosplit
function assert_rank_held(r: LockRank) {
}

//go:nosplit
function world_stopped() {
}

//go:nosplit
function world_started() {
}

//go:nosplit
function assert_world_stopped() {
}

//go:nosplit
function assert_world_stopped_or_lock_held(l: &Mutex) {
}
