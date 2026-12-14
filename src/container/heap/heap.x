// Copyright 2009 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// Package heap provides heap operations for any type that implements
// heap.Interface. A heap is a tree with the property that each node is the
// minimum-valued node in its subtree.
//
// The minimum element in the tree is the root, at index 0.
//
// A heap is a common way to implement a priority queue. To build a priority
// queue, implement the Heap interface with the (negative) priority as the
// ordering for the Less method, so Push adds items while Pop removes the
// highest-priority item from the queue. The Examples include such an
// implementation; the file example_pq_test.go has the complete source.

// Translated from go1.27.5 src/container/heap/heap.go
module heap

import sort

// The Interface type describes the requirements
// for a type using the routines in this package.
// Any type that implements it may be used as a
// min-heap with the following invariants (established after
// `init` has been called or if the data is empty or sorted):
// !h.Less(j, i) for 0 <= i < h.Len() and 2*i+1 <= j <= 2*i+2 and j < h.Len()
// Note that `push` and `pop` in this interface are for package heap's
// implementation to call. To add and remove things from the heap,
// use [heap.Push] and [heap.Pop].
export interface Interface extends sort::Interface {
    function push(x: any)
    function pop() -> any
}

// init establishes the heap invariants required by the other routines in this package.
// Init is idempotent with respect to the heap invariants
// and may be called whenever the heap invariants may have been invalidated.
// The complexity is O(n) where n = h.Len().
export function init(h: Interface) {
    let n = h.len()
    {
        let mutable i = n / 2 - 1
        while i >= 0 {
            down(h, i, n)
            i -= 1
        }
    }
}

// push pushes the element x onto the heap.
// The complexity is O(log n) where n = h.Len().
export function push(h: Interface, x: any) {
    h.push(x)
    up(h, h.len() - 1)
}

// pop removes and returns the minimum element (according to Less) from the heap.
// The complexity is O(log n) where n = h.Len().
// Pop is equivalent to [Remove](h, 0).
export function pop(h: Interface) -> any {
    let n = h.len() - 1
    h.swap(0, n)
    down(h, 0, n)
    return h.pop()
}

// remove removes and returns the element at index i from the heap.
// The complexity is O(log n) where n = h.Len().
export function remove(h: Interface, i: integer) -> any {
    let n = h.len() - 1
    if n != i {
        h.swap(i, n)
        if not down(h, i, n) {
            up(h, i)
        }
    }
    return h.pop()
}

// fix re-establishes the heap ordering after the element at index i has changed its value.
// Changing the value of the element at index i and then calling Fix is equivalent to,
// but less expensive than, calling [Remove](h, i) followed by a Push of the new value.
// The complexity is O(log n) where n = h.Len().
export function fix(h: Interface, i: integer) {
    if not down(h, i, h.len()) {
        up(h, i)
    }
}

function up(h: Interface, mutable j: integer) {
    loop {
        let i = (j - 1) / 2
        if i == j or not h.less(j, i) {
            break
        }
        h.swap(i, j)
        j = i
    }
}

function down(h: Interface, i0: integer, n: integer) -> boolean {
    let mutable i = i0
    loop {
        let j1 = 2 * i + 1
        if j1 >= n or j1 < 0 {
            break
        }
        let mutable j = j1
        {
            let j2 = j1 + 1
            if j2 < n and h.less(j2, j1) {
                j = j2
            }
        }
        if not h.less(j, i) {
            break
        }
        h.swap(i, j)
        i = j
    }
    return i > i0
}
