// Copyright 2018 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/cmd/compile/internal/ssa/biasedsparsemap.go
module ssa

import math
import unsafe as _

// A biasedSparseMap is a sparseMap for integers between J and K inclusive,
// where J might be somewhat larger than zero (and K-J is probably much smaller than J).
// (The motivating use case is the line numbers of statements for a single function.)
// Not all features of a SparseMap are exported, and it is also easy to treat a
// biasedSparseMap like a SparseSet.
struct BiasedSparseMap {
    s: &SparseMap,
    first: integer,
}

//go:linkname new_biased_sparse_map cmd/compile/internal/ssa.newBiasedSparseMap
// new_biased_sparse_map returns a new biasedSparseMap for values between first and last, inclusive.
function new_biased_sparse_map(first: integer, last: integer) -> &BiasedSparseMap {
    if first > last {
        return &BiasedSparseMap { first: math::MAX_INT32, s: nil }
    }
    return &BiasedSparseMap { first: first, s: new_sparse_map(1 + last - first) }
}

// BiasedSparseMap.cap returns one more than the largest key valid for s
function (mutable s: &BiasedSparseMap).cap() -> integer {
    if s == nil or s.s == nil {
        return 0
    }
    return s.s.cap() + s.first
}

// BiasedSparseMap.size returns the number of entries stored in s
function (mutable s: &BiasedSparseMap).size() -> integer {
    if s == nil or s.s == nil {
        return 0
    }
    return s.s.size()
}

// BiasedSparseMap.contains reports whether x is a key in s
function (mutable s: &BiasedSparseMap).contains(x: uint) -> boolean {
    if s == nil or s.s == nil {
        return false
    }
    if x as integer < s.first {
        return false
    }
    if x as integer >= s.cap() {
        return false
    }
    return s.s.contains(((x as integer) - s.first) as ID)
}

// BiasedSparseMap.get returns the value s maps for key x and true, or
// 0/false if x is not mapped or is out of range for s.
function (mutable s: &BiasedSparseMap).get(x: uint) -> (int32, boolean) {
    if s == nil or s.s == nil {
        return (0, false)
    }
    if x as integer < s.first {
        return (0, false)
    }
    if x as integer >= s.cap() {
        return (0, false)
    }
    let k = ((x as integer) - s.first) as ID
    if not s.s.contains(k) {
        return (0, false)
    }
    return s.s.get(k)
}

// BiasedSparseMap.get_entry returns the i'th key and value stored in s,
// where 0 <= i < s.size()
function (mutable s: &BiasedSparseMap).get_entry(i: integer) -> (uint, int32) {
    let mutable x: uint = 0
    let mutable v: int32 = 0
    let e = s.s.contents()[i]
    x = ((e.key as integer) + s.first) as uint
    v = e.val
    return (x, v)
}

// add inserts x->v into s, provided that x is in the range of keys stored in s.
function (mutable s: &BiasedSparseMap).set(x: uint, v: int32) {
    if x as integer < s.first or x as integer >= s.cap() {
        return
    }
    s.s.set(((x as integer) - s.first) as ID, v)
}

// BiasedSparseMap.remove removes key x from s.
function (mutable s: &BiasedSparseMap).remove(x: uint) {
    if x as integer < s.first or x as integer >= s.cap() {
        return
    }
    s.s.remove(((x as integer) - s.first) as ID)
}

function (mutable s: &BiasedSparseMap).clear() {
    if s.s != nil {
        s.s.clear()
    }
}
