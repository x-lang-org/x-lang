// Copyright 2010 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// Export guts for testing.
// Since testing imports os and os imports internal/poll,
// the internal/poll tests can not be in package poll.

// Translated from go1.27.5 src/internal/poll/export_test.go
module poll

import unsafe as _

//go:linkname consume internal/poll.Consume
export let consume = consume_inner

export struct XFDMutex {
    fd_mutex: FdMutex,
}

function (self_recv: &XFDMutex).rwlock(read: boolean, wait: boolean) -> boolean {
    return self_recv.fd_mutex.rwlock(read, wait)
}

function (self_recv: &XFDMutex).rwunlock(read: boolean) -> boolean {
    return self_recv.fd_mutex.rwunlock(read)
}

export function (mutable mu: &XFDMutex).incref() -> boolean {
    return mu.fd_mutex.incref()
}

export function (mutable mu: &XFDMutex).incref_and_close() -> boolean {
    return mu.fd_mutex.incref_and_close()
}

export function (mutable mu: &XFDMutex).decref() -> boolean {
    return mu.fd_mutex.decref()
}

export function (mutable mu: &XFDMutex).rw_lock(read: boolean) -> boolean {
    return mu.fd_mutex.rwlock(read, WAIT_LOCK)
}

export function (mutable mu: &XFDMutex).rw_unlock(read: boolean) -> boolean {
    return mu.fd_mutex.rwunlock(read)
}
