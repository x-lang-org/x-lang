// Copyright 2024 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/slices/iter.go
module slices

import cmp
import iter

// all returns an iterator over index-value pairs in the slice
// in the usual order.
export function all<Slice: [E], E>(s: Slice) -> iter::Seq2<integer, E> {
    return function(yield: (integer, E) -> boolean) {
        for (i, v) in s {
            if not yield(i, v) {
                return
            }
        }
    }
}

// backward returns an iterator over index-value pairs in the slice,
// traversing it backward with descending indices.
export function backward<Slice: [E], E>(s: Slice) -> iter::Seq2<integer, E> {
    return function(yield: (integer, E) -> boolean) {
        {
            let mutable i = s.length() - 1
            while i >= 0 {
                if not yield(i, s[i]) {
                    return
                }
                i -= 1
            }
        }
    }
}

// values returns an iterator that yields the slice elements in order.
export function values<Slice: [E], E>(s: Slice) -> iter::Seq<E> {
    return function(yield: (E) -> boolean) {
        for v in s {
            if not yield(v) {
                return
            }
        }
    }
}

// append_seq appends the values from seq to the slice and
// returns the extended slice.
// If seq is empty, the result preserves the nilness of s.
export function append_seq<Slice: [E], E>(mutable s: Slice, seq: iter::Seq<E>) -> Slice {
    for v in seq {
        s = s.appending(v)
    }
    return s
}

// collect collects values from seq into a new slice and returns it.
// If seq is empty, the result is nil.
export function collect<E>(seq: iter::Seq<E>) -> [E] {
    return append_seq(nil as [E], seq)
}

// sorted collects values from seq into a new slice, sorts the slice,
// and returns it.
// If seq is empty, the result is nil.
export function sorted<E: cmp::Ordered>(seq: iter::Seq<E>) -> [E] {
    let s = collect(seq)
    sort(s)
    return s
}

// sorted_func collects values from seq into a new slice, sorts the slice
// using the comparison function, and returns it.
// If seq is empty, the result is nil.
export function sorted_func<E>(seq: iter::Seq<E>, cmp: (E, E) -> integer) -> [E] {
    let s = collect(seq)
    sort_func(s, cmp)
    return s
}

// sorted_stable_func collects values from seq into a new slice.
// It then sorts the slice while keeping the original order of equal elements,
// using the comparison function to compare elements.
// It returns the new slice.
// If seq is empty, the result is nil.
export function sorted_stable_func<E>(seq: iter::Seq<E>, cmp: (E, E) -> integer) -> [E] {
    let s = collect(seq)
    sort_stable_func(s, cmp)
    return s
}

// chunk returns an iterator over consecutive sub-slices of up to n elements of s.
// All but the last sub-slice will have size n.
// All sub-slices are clipped to have no capacity beyond the length.
// If s is empty, the sequence is empty: there is no empty slice in the sequence.
// Chunk panics if n is less than 1.
export function chunk<Slice: [E], E>(s: Slice, n: integer) -> iter::Seq<Slice> {
    if n < 1 {
        panic("cannot be less than 1")
    }
    return function(yield: (Slice) -> boolean) {
        {
            let mutable i = 0
            while i < s.length() {
                let end = __x_min__(n, s[i..].length())
                if not yield(s[i..<i + end].clip()) {
                    return
                }
                i += n
            }
        }
    }
}
