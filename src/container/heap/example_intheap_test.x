// Copyright 2012 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// This example demonstrates an integer heap built using the heap interface.

// Translated from go1.27.5 src/container/heap/example_intheap_test.go
module heap_test

import container.heap
import fmt

// An IntHeap is a min-heap of ints.
export type IntHeap = [integer]

export function (h: IntHeap).len() -> integer {
    return h.length()
}

export function (h: IntHeap).less(i: integer, j: integer) -> boolean {
    return h[i] < h[j]
}

export function (mutable h: IntHeap).swap(i: integer, j: integer) {
    (h[i], h[j]) = (h[j], h[i])
}

export function (mutable h: &IntHeap).push(x: any) {
    *h = (*h).appending(assert_as<integer>(x))
}

export function (mutable h: &IntHeap).pop() -> any {
    let old = *h
    let n = old.length()
    let x = old[n - 1]
    *h = old[0..<n - 1]
    return x
}

// This example inserts several ints into an IntHeap, checks the minimum,
// and removes them in order of priority.
export function example_int_heap() {
    let h = &IntHeap { 2, 1, 5 }
    heap::init(h)
    heap::push(h, 3)
    fmt::printf("minimum: %d\n", (*h)[0])
    while h.len() > 0 {
        fmt::printf("%d ", heap::pop(h))
    }
}
