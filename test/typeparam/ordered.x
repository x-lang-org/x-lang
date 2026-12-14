// run
// Copyright 2021 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.1 — test/typeparam/ordered.x
module main

import fmt
import math
import sort

export interface Ordered = integer | int8 | int16 | int32 | int64 | uint | uint8 | uint16 | uint32 | uint64 | uintptr | float32 | float | string

type OrderedSlice<Elem: Ordered> = [Elem]

export function (s: OrderedSlice<Elem>).len() -> integer {
    return s.length()
}

export function (s: OrderedSlice<Elem>).less(i: integer, j: integer) -> boolean {
    if s[i] < s[j] {
        return true
    }
    let is_nan = function(f: Elem) -> boolean {
        return f != f
    }
    if is_nan(s[i]) and not is_nan(s[j]) {
        return true
    }
    return false
}

export function (mutable s: OrderedSlice<Elem>).swap(i: integer, j: integer) {
    (s[i], s[j]) = (s[j], s[i])
}

function ordered_slice<Elem: Ordered>(s: [Elem]) {
    sort::sort(s as OrderedSlice<Elem>)
}

let ints = [74, 59, 238, -784, 9845, 959, 905, 0, 0, 42, 7586, -5467984, 7586]

let float64s = [
    74.3, 59.0, math::inf(1), 238.2, -784.0, 2.3, math::nan(), math::nan(), math::inf(-1),
    9845.768, -959.7485, 905, 7.8, 7.8
]

let strings = ["", "Hello", "foo", "bar", "foo", "f00", "%*&^*&^&", "***"]

export function test_sort_ordered_ints() -> boolean {
    return test_ordered("ints", ints, sort::ints)
}

export function test_sort_ordered_float64s() -> boolean {
    return test_ordered("float64s", float64s, sort::float64s)
}

export function test_sort_ordered_strings() -> boolean {
    return test_ordered("strings", strings, sort::strings)
}

function test_ordered<Elem: Ordered>(name: string, s: [Elem], sorter: ([Elem]) -> unit) -> boolean {
    let s1 = ([Elem])::with_length(s.length())
    s1.copy_from(s)
    let s2 = ([Elem])::with_length(s.length())
    s2.copy_from(s)
    ordered_slice(s1)
    sorter(s2)
    let mutable ok = true
    if not slice_eq(s1, s2) {
        fmt::printf("%s: got %v, want %v", name, s1, s2)
        ok = false
    }
    {
        let mutable i = s1.length() - 1
        while i > 0 {
            if s1[i] < s1[i - 1] {
                fmt::printf("%s: element %d (%v) < element %d (%v)", name, i, s1[i], i - 1, s1[i - 1])
                ok = false
            }
            i -= 1
        }
    }
    return ok
}

function slice_eq<Elem: Ordered>(s1: [Elem], s2: [Elem]) -> boolean {
    for (i, v1) in s1 {
        let v2 = s2[i]
        if v1 != v2 {
            let is_nan = function(f: Elem) -> boolean {
                return f != f
            }
            if not is_nan(v1) or not is_nan(v2) {
                return false
            }
        }
    }
    return true
}

function main() {
    if not test_sort_ordered_ints() or not test_sort_ordered_float64s() or not test_sort_ordered_strings() {
        panic("failure")
    }
}
