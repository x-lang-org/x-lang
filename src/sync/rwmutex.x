// Copyright 2009 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/sync/rwmutex.go
module sync

import internal.race
import sync.atomic
import unsafe

// A RWMutex is a reader/writer mutual exclusion lock.
// The lock can be held by an arbitrary number of readers or a single writer.
// The zero value for a RWMutex is an unlocked mutex.
// A RWMutex must not be copied after first use.
// If any task calls `RWMutex.lock` while the lock is already held by
// one or more readers, concurrent calls to `RWMutex.r_lock` will block until
// the writer has acquired (and released) the lock, to ensure that
// the lock eventually becomes available to the writer.
// Note that this prohibits recursive read-locking.
// A `RWMutex.r_lock` cannot be upgraded into a `RWMutex.lock`,
// nor can a `RWMutex.lock` be downgraded into a `RWMutex.r_lock`.
// In the terminology of [the Go memory model],
// the n'th call to `RWMutex.unlock` “synchronizes before” the m'th call to Lock
// for any n < m, just as for `Mutex`.
// For any call to RLock, there exists an n such that
// the n'th call to Unlock “synchronizes before” that call to RLock,
// and the corresponding call to `RWMutex.r_unlock` “synchronizes before”
// the n+1'th call to Lock.
// [the Go memory model]: https://go.dev/ref/mem
export struct RWMutex {
    w: Mutex,
    writer_sem: uint32,
    reader_sem: uint32,
    reader_count: atomic::Int32,
    reader_wait: atomic::Int32,
}

const RWMUTEX_MAX_READERS = 1 << 30

// RWMutex.r_lock locks rw for reading.
// It should not be used for recursive read locking; a blocked Lock
// call excludes new readers from acquiring the lock. See the
// documentation on the `RWMutex` type.
export function (mutable rw: &RWMutex).r_lock() {
    if race::ENABLED {
        race::read((&rw.w) as unsafe::Pointer)
        race::disable()
    }
    if rw.reader_count.add(1) < 0 {
        runtime_semacquire_rw_mutex_r(&rw.reader_sem, false, 0)
    }
    if race::ENABLED {
        race::enable()
        race::acquire((&rw.reader_sem) as unsafe::Pointer)
    }
}

// RWMutex.try_r_lock tries to lock rw for reading and reports whether it succeeded.
// Note that while correct uses of TryRLock do exist, they are rare,
// and use of TryRLock is often a sign of a deeper problem
// in a particular use of mutexes.
export function (mutable rw: &RWMutex).try_r_lock() -> boolean {
    if race::ENABLED {
        race::read((&rw.w) as unsafe::Pointer)
        race::disable()
    }
    loop {
        let c = rw.reader_count.load()
        if c < 0 {
            if race::ENABLED {
                race::enable()
            }
            return false
        }
        if rw.reader_count.compare_and_swap(c, c + 1) {
            if race::ENABLED {
                race::enable()
                race::acquire((&rw.reader_sem) as unsafe::Pointer)
            }
            return true
        }
    }
}

// RWMutex.r_unlock undoes a single `RWMutex.r_lock` call;
// it does not affect other simultaneous readers.
// It is a run-time error if rw is not locked for reading
// on entry to RUnlock.
export function (mutable rw: &RWMutex).r_unlock() {
    if race::ENABLED {
        race::read((&rw.w) as unsafe::Pointer)
        race::release_merge((&rw.writer_sem) as unsafe::Pointer)
        race::disable()
    }
    {
        let r = rw.reader_count.add(-1)
        if r < 0 {
            rw.r_unlock_slow(r)
        }
    }
    if race::ENABLED {
        race::enable()
    }
}

function (mutable rw: &RWMutex).r_unlock_slow(r: int32) {
    if r + 1 == 0 or r + 1 == -RWMUTEX_MAX_READERS {
        race::enable()
        fatal("sync: RUnlock of unlocked RWMutex")
    }
    if rw.reader_wait.add(-1) == 0 {
        runtime_semrelease(&rw.writer_sem, false, 1)
    }
}

// RWMutex.lock locks rw for writing.
// If the lock is already locked for reading or writing,
// Lock blocks until the lock is available.
export function (mutable rw: &RWMutex).lock() {
    if race::ENABLED {
        race::read((&rw.w) as unsafe::Pointer)
        race::disable()
    }
    rw.w.lock()
    let r = rw.reader_count.add(-RWMUTEX_MAX_READERS) + RWMUTEX_MAX_READERS
    if r != 0 and rw.reader_wait.add(r) != 0 {
        runtime_semacquire_rw_mutex(&rw.writer_sem, false, 0)
    }
    if race::ENABLED {
        race::enable()
        race::acquire((&rw.reader_sem) as unsafe::Pointer)
        race::acquire((&rw.writer_sem) as unsafe::Pointer)
    }
}

// RWMutex.try_lock tries to lock rw for writing and reports whether it succeeded.
// Note that while correct uses of TryLock do exist, they are rare,
// and use of TryLock is often a sign of a deeper problem
// in a particular use of mutexes.
export function (mutable rw: &RWMutex).try_lock() -> boolean {
    if race::ENABLED {
        race::read((&rw.w) as unsafe::Pointer)
        race::disable()
    }
    if not rw.w.try_lock() {
        if race::ENABLED {
            race::enable()
        }
        return false
    }
    if not rw.reader_count.compare_and_swap(0, -RWMUTEX_MAX_READERS) {
        rw.w.unlock()
        if race::ENABLED {
            race::enable()
        }
        return false
    }
    if race::ENABLED {
        race::enable()
        race::acquire((&rw.reader_sem) as unsafe::Pointer)
        race::acquire((&rw.writer_sem) as unsafe::Pointer)
    }
    return true
}

// RWMutex.unlock unlocks rw for writing. It is a run-time error if rw is
// not locked for writing on entry to Unlock.
// As with Mutexes, a locked `RWMutex` is not associated with a particular
// task. One task may `RWMutex.r_lock` (`RWMutex.lock`) a RWMutex and then
// arrange for another task to `RWMutex.r_unlock` (`RWMutex.unlock`) it.
export function (mutable rw: &RWMutex).unlock() {
    if race::ENABLED {
        race::read((&rw.w) as unsafe::Pointer)
        race::release((&rw.reader_sem) as unsafe::Pointer)
        race::disable()
    }
    let r = rw.reader_count.add(RWMUTEX_MAX_READERS)
    if r >= RWMUTEX_MAX_READERS {
        race::enable()
        fatal("sync: Unlock of unlocked RWMutex")
    }
    {
        let mutable i = 0
        while i < r as integer {
            runtime_semrelease(&rw.reader_sem, false, 0)
            i += 1
        }
    }
    rw.w.unlock()
    if race::ENABLED {
        race::enable()
    }
}

// syscall_has_waiting_readers reports whether any task is waiting
// to acquire a read lock on rw. This exists because syscall.ForkLock
// is an RWMutex, and we can't change that without breaking compatibility.
// We don't need or want RWMutex semantics for ForkLock, and we use
// this private API to avoid having to change the type of ForkLock.
// For more details see the syscall package.
//go:linkname syscall_has_waiting_readers syscall.hasWaitingReaders
function syscall_has_waiting_readers(mutable rw: &RWMutex) -> boolean {
    let r = rw.reader_count.load()
    return r < 0 and r + RWMUTEX_MAX_READERS > 0
}

// RWMutex.r_locker returns a `Locker` interface that implements
// the `Locker.lock` and `Locker.unlock` methods by calling rw.RLock and rw.RUnlock.
export function (rw: &RWMutex).r_locker() -> Locker {
    return rw as &Rlocker
}

type Rlocker = RWMutex

export function (r: &Rlocker).lock() {
    (r as &RWMutex).r_lock()
}

export function (r: &Rlocker).unlock() {
    (r as &RWMutex).r_unlock()
}
