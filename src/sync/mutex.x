// Copyright 2009 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// Package sync provides basic synchronization primitives such as mutual
// exclusion locks. Other than the [Once] and [WaitGroup] types, most are intended
// for use by low-level library routines. Higher-level synchronization is
// better done via channels and communication.
//
// Values containing the types defined in this package should not be copied.

// Translated from go1.27.5 src/sync/mutex.go
module sync

import internal.sync as isync

// A Mutex is a mutual exclusion lock.
// The zero value for a Mutex is an unlocked mutex.
// A Mutex must not be copied after first use.
// In the terminology of [the Go memory model],
// the n'th call to `Mutex.unlock` “synchronizes before” the m'th call to `Mutex.lock`
// for any n < m.
// A successful call to `Mutex.try_lock` is equivalent to a call to Lock.
// A failed call to TryLock does not establish any “synchronizes before”
// relation at all.
// [the Go memory model]: https://go.dev/ref/mem
export struct Mutex {
    _no_copy: NoCopy,
    mu: isync::Mutex,
}

// A Locker represents an object that can be locked and unlocked.
export interface Locker {
    function lock()
    function unlock()
}

// Mutex.lock locks m.
// If the lock is already in use, the calling task
// blocks until the mutex is available.
export function (mutable m: &Mutex).lock() {
    m.mu.lock()
}

// Mutex.try_lock tries to lock m and reports whether it succeeded.
// Note that while correct uses of TryLock do exist, they are rare,
// and use of TryLock is often a sign of a deeper problem
// in a particular use of mutexes.
export function (mutable m: &Mutex).try_lock() -> boolean {
    return m.mu.try_lock()
}

// Mutex.unlock unlocks m.
// It is a run-time error if m is not locked on entry to Unlock.
// A locked `Mutex` is not associated with a particular task.
// It is allowed for one task to lock a Mutex and then
// arrange for another task to unlock it.
export function (mutable m: &Mutex).unlock() {
    m.mu.unlock()
}
