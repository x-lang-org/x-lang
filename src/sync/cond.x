// Copyright 2011 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/sync/cond.go
module sync

import sync.atomic
import unsafe

// Cond implements a condition variable, a rendezvous point
// for tasks waiting for or announcing the occurrence
// of an event.
// Each Cond has an associated Locker L (often a `&Mutex` or `&RWMutex`),
// which must be held when changing the condition and
// when calling the `Cond.wait` method.
// A Cond must not be copied after first use.
// In the terminology of [the Go memory model], Cond arranges that
// a call to `Cond.broadcast` or `Cond.signal` “synchronizes before” any Wait call
// that it unblocks.
// For many simple use cases, users will be better off using channels than a
// Cond (Broadcast corresponds to closing a channel, and Signal corresponds to
// sending on a channel).
// For more on replacements for `sync::cond`, see [Roberto Clapis's series on
// advanced concurrency patterns], as well as [Bryan Mills's talk on concurrency
// patterns].
// [the Go memory model]: https://go.dev/ref/mem
// [Roberto Clapis's series on advanced concurrency patterns]: https://blogtitle.github.io/categories/concurrency/
// [Bryan Mills's talk on concurrency patterns]: https://drive.google.com/file/d/1nPdvhB0PutEJzdCq5ms6UI58dp50fcAN/view
export struct Cond {
    no_copy: NoCopy,
    export l: Locker,
    notify: NotifyList,
    checker: CopyChecker,
}

//go:linkname new_cond sync.NewCond
// new_cond returns a new Cond with Locker l.
export function new_cond(l: Locker) -> &Cond {
    return &Cond { l: l }
}

// Cond.wait atomically unlocks c.L and suspends execution
// of the calling task. After later resuming execution,
// Wait locks c.L before returning. Unlike in other systems,
// Wait cannot return unless awoken by `Cond.broadcast` or `Cond.signal`.
// Because c.L is not locked while Wait is waiting, the caller
// typically cannot assume that the condition is true when
// Wait returns. Instead, the caller should Wait in a loop:
// c.L.Lock()
// for !condition() {
// c.Wait()
// }
// ... make use of condition ...
// c.L.Unlock()
export function (mutable c: &Cond).wait() {
    c.checker.check()
    let t = runtime_notify_list_add(&c.notify)
    c.l.unlock()
    runtime_notify_list_wait(&c.notify, t)
    c.l.lock()
}

// Cond.signal wakes one task waiting on c, if there is any.
// It is allowed but not required for the caller to hold c.L
// during the call.
// Signal() does not affect task scheduling priority; if other tasks
// are attempting to lock c.L, they may be awoken before a "waiting" task.
export function (mutable c: &Cond).signal() {
    c.checker.check()
    runtime_notify_list_notify_one(&c.notify)
}

// Cond.broadcast wakes all tasks waiting on c.
// It is allowed but not required for the caller to hold c.L during the call.
// The time it takes to run Broadcast is proportional to the number of waiting tasks;
// be aware that holding the lock across a call to Broadcast
// will extend the amount of time that the lock is held.
export function (mutable c: &Cond).broadcast() {
    c.checker.check()
    runtime_notify_list_notify_all(&c.notify)
}

// CopyChecker holds back pointer to itself to detect object copying.
type CopyChecker = uintptr

function (c: &CopyChecker).check() {
    if (*c) as uintptr != c as unsafe::Pointer as uintptr and not atomic::compare_and_swap_uintptr(c as &uintptr, 0, c as unsafe::Pointer as uintptr) and (*c) as uintptr != c as unsafe::Pointer as uintptr {
        panic("sync.Cond is copied")
    }
}

// NoCopy may be added to structs which must not be copied
// after the first use.
// See https://golang.org/issues/8005#issuecomment-190753527
// for details.
// Note that it must not be embedded, due to the Lock and Unlock methods.
struct NoCopy {}

// NoCopy.lock is a no-op used by -copylocks checker from `go vet`.
export function (&NoCopy).lock() {
}

export function (&NoCopy).unlock() {
}
