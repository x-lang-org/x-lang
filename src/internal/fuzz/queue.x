// Copyright 2021 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/internal/fuzz/queue.go
module fuzz

// Queue holds a growable sequence of inputs for fuzzing and minimization.
// For now, this is a simple ring buffer
// (https://en.wikipedia.org/wiki/Circular_buffer).
// TODO(golang.org/issue/46224): use a prioritization algorithm based on input
// size, previous duration, coverage, and any other metrics that seem useful.
struct Queue {
    elems: [any],
    head: integer,
    len: integer,
}

function (q: &Queue).cap() -> integer {
    return q.elems.length()
}

function (mutable q: &Queue).grow() {
    let old_cap = q.cap()
    let mutable new_cap = old_cap * 2
    if new_cap == 0 {
        new_cap = 8
    }
    let mutable new_elems = ([any])::with_length(new_cap)
    let old_len = q.len
    {
        let mutable i = 0
        while i < old_len {
            new_elems[i] = q.elems[(q.head + i) % old_cap]
            i += 1
        }
    }
    q.elems = new_elems
    q.head = 0
}

function (mutable q: &Queue).enqueue(e: any) {
    if q.len + 1 > q.cap() {
        q.grow()
    }
    let i = (q.head + q.len) % q.cap()
    q.elems[i] = e
    q.len += 1
}

function (mutable q: &Queue).dequeue() -> (any, boolean) {
    if q.len == 0 {
        return (nil, false)
    }
    let e = q.elems[q.head]
    q.elems[q.head] = nil
    q.head = (q.head + 1) % q.cap()
    q.len -= 1
    return (e, true)
}

function (q: &Queue).peek() -> (any, boolean) {
    if q.len == 0 {
        return (nil, false)
    }
    return (q.elems[q.head], true)
}

function (mutable q: &Queue).clear() {
    *q = Queue {}
}
