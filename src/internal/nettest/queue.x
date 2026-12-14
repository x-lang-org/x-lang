// Copyright 2026 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/internal/nettest/queue.go
module nettest

struct Queue<T> {
    head_pos: integer,
    head: [T],
    tail: [T],
}

function (q: &Queue<T>).len() -> integer {
    return q.head[q.head_pos..].length() + q.tail.length()
}

function (mutable q: &Queue<T>).push(v: T) {
    q.tail = q.tail.appending(v)
}

function (mutable q: &Queue<T>).pop() -> T {
    let zero: T = T::zero()
    if q.head_pos >= q.head.length() {
        if q.tail.length() == 0 {
            return zero
        }
        (q.head, q.head_pos, q.tail) = (q.tail, 0, q.head[..<0])
    }
    let v = q.head[q.head_pos]
    q.head[q.head_pos] = zero
    q.head_pos += 1
    return v
}
