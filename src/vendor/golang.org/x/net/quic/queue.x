// Copyright 2023 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/vendor/golang.org/x/net/quic/queue.go
module quic

import context

// A queue is an unbounded queue of some item (new connections and streams).
struct Queue<T> {
    gate: Gate,
    err: Error,
    q: [T],
}

function new_queue<T>() -> Queue<T> {
    return Queue<T> { gate: new_gate() }
}

// Queue.close closes the queue, causing pending and future pop operations
// to return immediately with err.
function (mutable q: &Queue<T>).close(err: Error) {
    q.gate.lock()
    defer q.unlock()
    if q.err == nil {
        q.err = err
    }
}

// Queue.put appends an item to the queue.
// It returns true if the item was added, false if the queue is closed.
function (mutable q: &Queue<T>).put(v: T) -> boolean {
    q.gate.lock()
    defer q.unlock()
    if q.err != nil {
        return false
    }
    q.q = q.q.appending(v)
    return true
}

// Queue.get removes the first item from the queue, blocking until ctx is done, an item is available,
// or the queue is closed.
function (mutable q: &Queue<T>).get(ctx: context::Context) -> (T, Error) {
    let zero: T = T::zero()
    {
        let err = q.gate.wait_and_lock(ctx)
        if err != nil {
            return (zero, err)
        }
    }
    defer q.unlock()
    if q.err != nil {
        return (zero, q.err)
    }
    let v = q.q[0]
    q.q[..].copy_from(q.q[1..])
    q.q[q.q.length() - 1] = zero
    q.q = q.q[..<q.q.length() - 1]
    return (v, nil)
}

function (mutable q: &Queue<T>).unlock() {
    q.gate.unlock(q.err != nil or q.q.length() > 0)
}
