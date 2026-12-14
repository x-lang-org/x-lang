// Copyright 2021 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.1 — test/typeparam/sliceimp.dir/main.x
module main

import "./a"
import fmt
import math
import strings

export interface IntegerValue = integer | int8 | int16 | int32 | int64 | uint | uint8 | uint16 | uint32 | uint64 | uintptr

export function test_equal() {
    let s1 = [1, 2, 3]
    if not a::equal(s1, s1) {
        panic(fmt::sprintf("a.Equal(%v, %v) = false, want true", s1, s1))
    }
    let mutable s2 = [1, 2, 3]
    if not a::equal(s1, s2) {
        panic(fmt::sprintf("a.Equal(%v, %v) = false, want true", s1, s2))
    }
    s2 = s2.appending(4)
    if a::equal(s1, s2) {
        panic(fmt::sprintf("a.Equal(%v, %v) = true, want false", s1, s2))
    }
    let s3 = [1, 2, math::nan()]
    if not a::equal(s3, s3) {
        panic(fmt::sprintf("a.Equal(%v, %v) = false, want true", s3, s3))
    }
    if a::equal(s1, nil) {
        panic(fmt::sprintf("a.Equal(%v, nil) = true, want false", s1))
    }
    if a::equal(nil, s1) {
        panic(fmt::sprintf("a.Equal(nil, %v) = true, want false", s1))
    }
    if not a::equal(s1[..<0], nil) {
        panic(fmt::sprintf("a.Equal(%v, nil = false, want true", s1[..<0]))
    }
}

function off_by_one<Elem: IntegerValue>(a: Elem, b: Elem) -> boolean {
    return a == b + 1 or a == b - 1
}

export function test_equal_fn() {
    let s1 = [1, 2, 3]
    let s2 = [2, 3, 4]
    if a::equal_fn(s1, s1, off_by_one<integer>) {
        panic(fmt::sprintf("a.EqualFn(%v, %v, offByOne) = true, want false", s1, s1))
    }
    if not a::equal_fn(s1, s2, off_by_one<integer>) {
        panic(fmt::sprintf("a.EqualFn(%v, %v, offByOne) = false, want true", s1, s2))
    }
    if not a::equal_fn(s1[..<0], nil, off_by_one<integer>) {
        panic(fmt::sprintf("a.EqualFn(%v, nil, offByOne) = false, want true", s1[..<0]))
    }
    let s3 = ["a", "b", "c"]
    let s4 = ["A", "B", "C"]
    if not a::equal_fn(s3, s4, strings::equal_fold) {
        panic(fmt::sprintf("a.EqualFn(%v, %v, strings.EqualFold) = false, want true", s3, s4))
    }
}

export function test_map() {
    let s1 = [1, 2, 3]
    let s2 = a::map(s1, function(i: integer) -> float {
        return (i as float) * 2.5
    })
    {
        let want = [2.5, 5, 7.5]
        if not a::equal(s2, want) {
            panic(fmt::sprintf("a.Map(%v, ...) = %v, want %v", s1, s2, want))
        }
    }
    let s3 = ["Hello", "World"]
    let s4 = a::map(s3, strings::to_lower)
    {
        let want = ["hello", "world"]
        if not a::equal(s4, want) {
            panic(fmt::sprintf("a.Map(%v, strings.ToLower) = %v, want %v", s3, s4, want))
        }
    }
    let s5 = a::map(nil, function(i: integer) -> integer {
        return i
    })
    if s5.length() != 0 {
        panic(fmt::sprintf("a.Map(nil, identity) = %v, want empty slice", s5))
    }
}

export function test_reduce() {
    let s1 = [1, 2, 3]
    let r = a::reduce(s1, 0, function(f: float, i: integer) -> float {
        return (i as float) * 2.5 + f
    })
    {
        let want = 15.0
        if r != want {
            panic(fmt::sprintf("a.Reduce(%v, 0, ...) = %v, want %v", s1, r, want))
        }
    }
    {
        let got = a::reduce(nil, 0, function(i: integer, j: integer) -> integer {
            return i + j
        })
        if got != 0 {
            panic(fmt::sprintf("a.Reduce(nil, 0, add) = %v, want 0", got))
        }
    }
}

export function test_filter() {
    let s1 = [1, 2, 3]
    let s2 = a::filter(s1, function(i: integer) -> boolean {
        return i % 2 == 0
    })
    {
        let want = [2]
        if not a::equal(s2, want) {
            panic(fmt::sprintf("a.Filter(%v, even) = %v, want %v", s1, s2, want))
        }
    }
    {
        let s3 = a::filter(s1[..<0], function(i: integer) -> boolean {
            return true
        })
        if s3.length() > 0 {
            panic(fmt::sprintf("a.Filter(%v, identity) = %v, want empty slice", s1[..<0], s3))
        }
    }
}

export function test_max() {
    let s1 = [1, 2, 3, -5]
    {
        let got = a::slice_max(s1)
        let want = 3
        if got != want {
            panic(fmt::sprintf("a.Max(%v) = %d, want %d", s1, got, want))
        }
    }
    let s2 = ["aaa", "a", "aa", "aaaa"]
    {
        let got = a::slice_max(s2)
        let want = "aaaa"
        if got != want {
            panic(fmt::sprintf("a.Max(%v) = %q, want %q", s2, got, want))
        }
    }
    {
        let got = a::slice_max(s2[..<0])
        let want = ""
        if got != want {
            panic(fmt::sprintf("a.Max(%v) = %q, want %q", s2[..<0], got, want))
        }
    }
}

export function test_min() {
    let s1 = [1, 2, 3, -5]
    {
        let got = a::slice_min(s1)
        let want = -5
        if got != want {
            panic(fmt::sprintf("a.Min(%v) = %d, want %d", s1, got, want))
        }
    }
    let s2 = ["aaa", "a", "aa", "aaaa"]
    {
        let got = a::slice_min(s2)
        let want = "a"
        if got != want {
            panic(fmt::sprintf("a.Min(%v) = %q, want %q", s2, got, want))
        }
    }
    {
        let got = a::slice_min(s2[..<0])
        let want = ""
        if got != want {
            panic(fmt::sprintf("a.Min(%v) = %q, want %q", s2[..<0], got, want))
        }
    }
}

export function test_append() {
    let mutable s = [1, 2, 3]
    s = a::append(s, 4, 5, 6)
    let want = [1, 2, 3, 4, 5, 6]
    if not a::equal(s, want) {
        panic(fmt::sprintf("after a.Append got %v, want %v", s, want))
    }
}

export function test_copy() {
    let s1 = [1, 2, 3]
    let s2 = [4, 5]
    {
        let got = a::copy(s1, s2)
        if got != 2 {
            panic(fmt::sprintf("a.Copy returned %d, want 2", got))
        }
    }
    let want = [4, 5, 3]
    if not a::equal(s1, want) {
        panic(fmt::sprintf("after a.Copy got %v, want %v", s1, want))
    }
}

function main() {
    test_equal()
    test_equal_fn()
    test_map()
    test_reduce()
    test_filter()
    test_max()
    test_min()
    test_append()
    test_copy()
}
