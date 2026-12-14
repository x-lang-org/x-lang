// Copyright 2024 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.1 — src/internal/sync/runtime.x
module sync

import unsafe as _

// SemacquireMutex is like Semacquire, but for profiling contended
// Mutexes and RWMutexes.
// If lifo is true, queue waiter at the head of wait queue.
// skipframes is the number of frames to omit during tracing, counting from
// runtime_SemacquireMutex's caller.
// The different forms of this function just tell the runtime how to present
// the reason for waiting in a backtrace, and is used to compute some metrics.
// Otherwise they're functionally identical.
//x:linkname runtime_semacquire_mutex internal/sync.runtime_SemacquireMutex
extern function runtime_semacquire_mutex(s: &uint32, lifo: boolean, skipframes: integer)

// Semrelease atomically increments *s and notifies a waiting task
// if one is blocked in Semacquire.
// It is intended as a simple wakeup primitive for use by the synchronization
// library and should not be used directly.
// If handoff is true, pass count directly to the first waiter.
// skipframes is the number of frames to omit during tracing, counting from
// runtime_Semrelease's caller.
//x:linkname runtime_semrelease internal/sync.runtime_Semrelease
extern function runtime_semrelease(s: &uint32, handoff: boolean, skipframes: integer)

// Active spinning runtime support.
// runtime_canSpin reports whether spinning makes sense at the moment.
//x:linkname runtime_can_spin internal/sync.runtime_canSpin
extern function runtime_can_spin(i: integer) -> boolean

// runtime_do_spin does active spinning.
//x:linkname runtime_do_spin internal/sync.runtime_doSpin
extern function runtime_do_spin()

//x:linkname runtime_nanotime internal/sync.runtime_nanotime
extern function runtime_nanotime() -> int64

//x:linkname throw internal/sync.throw
extern function throw(_: string)

//x:linkname fatal internal/sync.fatal
extern function fatal(_: string)
