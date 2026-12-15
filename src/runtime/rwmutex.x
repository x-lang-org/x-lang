// Copyright 2017 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.2 — src/runtime/rwmutex.x
module runtime

import internal.runtime.atomic

// A rwmutex is a reader/writer mutual exclusion lock.
// The lock can be held by an arbitrary number of readers or a single writer.
// This is a variant of sync.RWMutex, for the runtime package.
// Like mutex, rwmutex blocks the calling M.
// It does not interact with the task scheduler.
struct Rwmutex {
    r_lock: Mutex_inner,
    readers: Muintptr,
    reader_pass: uint32,
    w_lock: Mutex_inner,
    writer: Muintptr,
    reader_count: atomic::Int32,
    reader_wait: atomic::Int32,
    read_rank: LockRank_inner,
}

// Lock ranking an rwmutex has two aspects:
// Semantic ranking: this rwmutex represents some higher level lock that
// protects some resource (e.g., allocmLock protects creation of new Ms). The
// read and write locks of that resource need to be represented in the lock
// rank.
// Internal ranking: as an implementation detail, rwmutex uses two mutexes:
// rLock and wLock. These have lock order requirements: wLock must be locked
// before rLock. This also needs to be represented in the lock rank.
// Semantic ranking is represented by acquiring readRank during read lock and
// writeRank during write lock.
// wLock is held for the duration of a write lock, so it uses writeRank
// directly, both for semantic and internal ranking. rLock is only held
// temporarily inside the rlock/lock methods, so it uses readRankInternal to
// represent internal ranking. Semantic ranking is represented by a separate
// acquire of readRank for the duration of a read lock.
// The lock ranking must document this ordering:
// - readRankInternal is a leaf lock.
// - readRank is taken before readRankInternal.
// - writeRank is taken before readRankInternal.
// - readRank is placed in the lock order wherever a read lock of this rwmutex
// belongs.
// - writeRank is placed in the lock order wherever a write lock of this
// rwmutex belongs.
function (mutable rw: &Rwmutex).init(read_rank: LockRank_inner, read_rank_internal: LockRank_inner, write_rank: LockRank_inner) {
    rw.read_rank = read_rank
    lock_init(&rw.r_lock, read_rank_internal)
    lock_init(&rw.w_lock, write_rank)
}

const RWMUTEX_MAX_READERS = 1 << 30

// Rwmutex.rlock locks rw for reading.
function (mutable rw: &Rwmutex).rlock() {
    acquire_lock_rank_and_m(rw.read_rank)
    lock_with_rank_may_acquire(&rw.r_lock, get_lock_rank(&rw.r_lock))
    if rw.reader_count.add(1) < 0 {
        systemstack(function() {
            lock_inner(&rw.r_lock)
            if rw.reader_pass > 0 {
                rw.reader_pass -= 1
                unlock_inner(&rw.r_lock)
            } else {
                let mutable m = getg_inner().m
                m.schedlink = rw.readers
                rw.readers.set(m)
                unlock_inner(&rw.r_lock)
                notesleep(&m.park)
                noteclear(&m.park)
            }
        })
    }
}

// Rwmutex.runlock undoes a single rlock call on rw.
function (mutable rw: &Rwmutex).runlock() {
    {
        let r = rw.reader_count.add(-1)
        if r < 0 {
            if r + 1 == 0 or r + 1 == -RWMUTEX_MAX_READERS {
                throw("runlock of unlocked rwmutex")
            }
            if rw.reader_wait.add(-1) == 0 {
                lock_inner(&rw.r_lock)
                let mutable w = rw.writer.ptr()
                if w != nil {
                    notewakeup(&w.park)
                }
                unlock_inner(&rw.r_lock)
            }
        }
    }
    release_lock_rank_and_m(rw.read_rank)
}

// Rwmutex.lock locks rw for writing.
function (mutable rw: &Rwmutex).lock() {
    lock_inner(&rw.w_lock)
    let mutable m = getg_inner().m
    let r = rw.reader_count.add(-RWMUTEX_MAX_READERS) + RWMUTEX_MAX_READERS
    lock_inner(&rw.r_lock)
    if r != 0 and rw.reader_wait.add(r) != 0 {
        systemstack(function() {
            rw.writer.set(m)
            unlock_inner(&rw.r_lock)
            notesleep(&m.park)
            noteclear(&m.park)
        })
    } else {
        unlock_inner(&rw.r_lock)
    }
}

// Rwmutex.unlock unlocks rw for writing.
function (mutable rw: &Rwmutex).unlock() {
    let mutable r = rw.reader_count.add(RWMUTEX_MAX_READERS)
    if r >= RWMUTEX_MAX_READERS {
        throw("unlock of unlocked rwmutex")
    }
    lock_inner(&rw.r_lock)
    while rw.readers.ptr() != nil {
        let mutable reader = rw.readers.ptr()
        rw.readers = reader.schedlink
        reader.schedlink.set(nil)
        notewakeup(&reader.park)
        r -= 1
    }
    rw.reader_pass += r as uint32
    unlock_inner(&rw.r_lock)
    unlock_inner(&rw.w_lock)
}
