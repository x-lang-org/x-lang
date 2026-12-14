// Copyright 2012 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/sync/runtime.go
module sync

import unsafe

//go:linkname runtime_semacquire sync.runtime_Semacquire
// Semacquire waits until *s > 0 and then atomically decrements it.
// It is intended as a simple sleep primitive for use by the synchronization
// library and should not be used directly.
extern function runtime_semacquire(s: &uint32)

//go:linkname runtime_semacquire_wait_group sync.runtime_SemacquireWaitGroup
// SemacquireWaitGroup is like Semacquire, but for WaitGroup.Wait.
extern function runtime_semacquire_wait_group(s: &uint32, synctest_durable: boolean)

//go:linkname runtime_semacquire_rw_mutex_r sync.runtime_SemacquireRWMutexR
// Semacquire(RW)Mutex(R) is like Semacquire, but for profiling contended
// Mutexes and RWMutexes.
// If lifo is true, queue waiter at the head of wait queue.
// skipframes is the number of frames to omit during tracing, counting from
// runtime_SemacquireMutex's caller.
// The different forms of this function just tell the runtime how to present
// the reason for waiting in a backtrace, and is used to compute some metrics.
// Otherwise they're functionally identical.
extern function runtime_semacquire_rw_mutex_r(s: &uint32, lifo: boolean, skipframes: integer)

//go:linkname runtime_semacquire_rw_mutex sync.runtime_SemacquireRWMutex
extern function runtime_semacquire_rw_mutex(s: &uint32, lifo: boolean, skipframes: integer)

//go:linkname runtime_semrelease sync.runtime_Semrelease
// Semrelease atomically increments *s and notifies a waiting task
// if one is blocked in Semacquire.
// It is intended as a simple wakeup primitive for use by the synchronization
// library and should not be used directly.
// If handoff is true, pass count directly to the first waiter.
// skipframes is the number of frames to omit during tracing, counting from
// runtime_Semrelease's caller.
extern function runtime_semrelease(s: &uint32, handoff: boolean, skipframes: integer)

//go:linkname runtime_notify_list_add sync.runtime_notifyListAdd
// See runtime/sema.go for documentation.
extern function runtime_notify_list_add(l: &NotifyList) -> uint32

//go:linkname runtime_notify_list_wait sync.runtime_notifyListWait
// See runtime/sema.go for documentation.
extern function runtime_notify_list_wait(l: &NotifyList, t: uint32)

//go:linkname runtime_notify_list_notify_all sync.runtime_notifyListNotifyAll
// See runtime/sema.go for documentation.
extern function runtime_notify_list_notify_all(l: &NotifyList)

//go:linkname runtime_notify_list_notify_one sync.runtime_notifyListNotifyOne
// See runtime/sema.go for documentation.
extern function runtime_notify_list_notify_one(l: &NotifyList)

//go:linkname runtime_notify_list_check sync.runtime_notifyListCheck
// Ensure that sync and runtime agree on size of notifyList.
extern function runtime_notify_list_check(size: uintptr)

function init() {
    let n = NotifyList {}
    runtime_notify_list_check(unsafe::sizeof(n))
}

extern function throw(_: string)

extern function fatal(_: string)
