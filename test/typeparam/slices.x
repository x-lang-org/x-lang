// run
// Copyright 2021 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// Package slices provides functions for basic operations on
// slices of any element type.

// X 0.0.1 — test/typeparam/slices.x
module main

import fmt
import math
import strings

export interface Ordered = integer | int8 | int16 | int32 | int64 | uint | uint8 | uint16 | uint32 | uint64 | uintptr | float32 | float | string

export interface IntegerValue = integer | int8 | int16 | int32 | int64 | uint | uint8 | uint16 | uint32 | uint64 | uintptr

// Max returns the maximum of two values of some ordered type.
function max<T: Ordered>(a: T, b: T) -> T {
    if a > b {
        return a
    }
    return b
}

// Min returns the minimum of two values of some ordered type.
function min<T: Ordered>(a: T, b: T) -> T {
    if a < b {
        return a
    }
    return b
}

// equal reports whether two slices are equal: the same length and all
// elements equal. All floating point NaNs are considered equal.
function equal<Elem: Comparable>(s1: [Elem], s2: [Elem]) -> boolean {
    if s1.length() != s2.length() {
        return false
    }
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

// equal_fn reports whether two slices are equal using a comparison
// function on each element.
function equal_fn<Elem>(s1: [Elem], s2: [Elem], eq: (Elem, Elem) -> boolean) -> boolean {
    if s1.length() != s2.length() {
        return false
    }
    for (i, v1) in s1 {
        let v2 = s2[i]
        if not eq(v1, v2) {
            return false
        }
    }
    return true
}

// map turns a []Elem1 to a []Elem2 using a mapping function.
function map<Elem1, Elem2>(s: [Elem1], f: (Elem1) -> Elem2) -> [Elem2] {
    let mutable r = ([Elem2])::with_length(s.length())
    for (i, v) in s {
        r[i] = f(v)
    }
    return r
}

// reduce reduces a []Elem1 to a single value of type Elem2 using
// a reduction function.
function reduce<Elem1, Elem2>(s: [Elem1], initializer: Elem2, f: (Elem2, Elem1) -> Elem2) -> Elem2 {
    let mutable r = initializer
    for v in s {
        r = f(r, v)
    }
    return r
}

// filter filters values from a slice using a filter function.
function filter<Elem>(s: [Elem], f: (Elem) -> boolean) -> [Elem] {
    let mutable r: [Elem] = nil
    for v in s {
        if f(v) {
            r = r.appending(v)
        }
    }
    return r
}

// _Max returns the maximum element in a slice of some ordered type.
// If the slice is empty it returns the zero value of the element type.
function slice_max<Elem: Ordered>(s: [Elem]) -> Elem {
    if s.length() == 0 {
        let zero: Elem = Elem::zero()
        return zero
    }
    return reduce(s[1..], s[0], max<Elem>)
}

// _Min returns the minimum element in a slice of some ordered type.
// If the slice is empty it returns the zero value of the element type.
function slice_min<Elem: Ordered>(s: [Elem]) -> Elem {
    if s.length() == 0 {
        let zero: Elem = Elem::zero()
        return zero
    }
    return reduce(s[1..], s[0], min<Elem>)
}

// append adds values to the end of a slice, returning a new slice.
// This is like the predeclared append function; it's an example
// of how to write it using generics. We used to write code like
// this before append was added to the language, but we had to write
// a separate copy for each type.
function append<T>(mutable s: [T], t: [T]...) -> [T] {
    let lens = s.length()
    let tot = lens + t.length()
    if tot <= s.capacity() {
        s = s[..<tot]
    } else {
        let news = ([T])::with_length_and_capacity(tot, tot + tot / 2)
        copy(news, s)
        s = news
    }
    copy(s[lens..<tot], t)
    return s
}

// copy copies values from t to s, stopping when either slice is full,
// returning the number of values copied. This is like the predeclared
// copy function; it's an example of how to write it using generics.
function copy<T>(mutable s: [T], t: [T]) -> integer {
    let mutable i = 0
    while i < s.length() and i < t.length() {
        s[i] = t[i]
        i += 1
    }
    return i
}

export function test_equal() {
    let s1 = [1, 2, 3]
    if not equal(s1, s1) {
        panic(fmt::sprintf("_Equal(%v, %v) = false, want true", s1, s1))
    }
    let mutable s2 = [1, 2, 3]
    if not equal(s1, s2) {
        panic(fmt::sprintf("_Equal(%v, %v) = false, want true", s1, s2))
    }
    s2 = s2.appending(4)
    if equal(s1, s2) {
        panic(fmt::sprintf("_Equal(%v, %v) = true, want false", s1, s2))
    }
    let s3 = [1, 2, math::nan()]
    if not equal(s3, s3) {
        panic(fmt::sprintf("_Equal(%v, %v) = false, want true", s3, s3))
    }
    if equal(s1, nil) {
        panic(fmt::sprintf("_Equal(%v, nil) = true, want false", s1))
    }
    if equal(nil, s1) {
        panic(fmt::sprintf("_Equal(nil, %v) = true, want false", s1))
    }
    if not equal(s1[..<0], nil) {
        panic(fmt::sprintf("_Equal(%v, nil = false, want true", s1[..<0]))
    }
}

function off_by_one<Elem: IntegerValue>(a: Elem, b: Elem) -> boolean {
    return a == b + 1 or a == b - 1
}

export function test_equal_fn() {
    let s1 = [1, 2, 3]
    let s2 = [2, 3, 4]
    if equal_fn(s1, s1, off_by_one<integer>) {
        panic(fmt::sprintf("_EqualFn(%v, %v, offByOne) = true, want false", s1, s1))
    }
    if not equal_fn(s1, s2, off_by_one<integer>) {
        panic(fmt::sprintf("_EqualFn(%v, %v, offByOne) = false, want true", s1, s2))
    }
    if not equal_fn(s1[..<0], nil, off_by_one<integer>) {
        panic(fmt::sprintf("_EqualFn(%v, nil, offByOne) = false, want true", s1[..<0]))
    }
    let s3 = ["a", "b", "c"]
    let s4 = ["A", "B", "C"]
    if not equal_fn(s3, s4, strings::equal_fold) {
        panic(fmt::sprintf("_EqualFn(%v, %v, strings.EqualFold) = false, want true", s3, s4))
    }
}

export function test_map() {
    let s1 = [1, 2, 3]
    let s2 = map(s1, function(i: integer) -> float {
        return (i as float) * 2.5
    })
    {
        let want = [2.5, 5, 7.5]
        if not equal(s2, want) {
            panic(fmt::sprintf("_Map(%v, ...) = %v, want %v", s1, s2, want))
        }
    }
    let s3 = ["Hello", "World"]
    let s4 = map(s3, strings::to_lower)
    {
        let want = ["hello", "world"]
        if not equal(s4, want) {
            panic(fmt::sprintf("_Map(%v, strings.ToLower) = %v, want %v", s3, s4, want))
        }
    }
    let s5 = map(nil, function(i: integer) -> integer {
        return i
    })
    if s5.length() != 0 {
        panic(fmt::sprintf("_Map(nil, identity) = %v, want empty slice", s5))
    }
}

export function test_reduce() {
    let s1 = [1, 2, 3]
    let r = reduce(s1, 0, function(f: float, i: integer) -> float {
        return (i as float) * 2.5 + f
    })
    {
        let want = 15.0
        if r != want {
            panic(fmt::sprintf("_Reduce(%v, 0, ...) = %v, want %v", s1, r, want))
        }
    }
    {
        let got = reduce(nil, 0, function(i: integer, j: integer) -> integer {
            return i + j
        })
        if got != 0 {
            panic(fmt::sprintf("_Reduce(nil, 0, add) = %v, want 0", got))
        }
    }
}

export function test_filter() {
    let s1 = [1, 2, 3]
    let s2 = filter(s1, function(i: integer) -> boolean {
        return i % 2 == 0
    })
    {
        let want = [2]
        if not equal(s2, want) {
            panic(fmt::sprintf("_Filter(%v, even) = %v, want %v", s1, s2, want))
        }
    }
    {
        let s3 = filter(s1[..<0], function(i: integer) -> boolean {
            return true
        })
        if s3.length() > 0 {
            panic(fmt::sprintf("_Filter(%v, identity) = %v, want empty slice", s1[..<0], s3))
        }
    }
}

export function test_max() {
    let s1 = [1, 2, 3, -5]
    {
        let got = slice_max(s1)
        let want = 3
        if got != want {
            panic(fmt::sprintf("_Max(%v) = %d, want %d", s1, got, want))
        }
    }
    let s2 = ["aaa", "a", "aa", "aaaa"]
    {
        let got = slice_max(s2)
        let want = "aaaa"
        if got != want {
            panic(fmt::sprintf("_Max(%v) = %q, want %q", s2, got, want))
        }
    }
    {
        let got = slice_max(s2[..<0])
        let want = ""
        if got != want {
            panic(fmt::sprintf("_Max(%v) = %q, want %q", s2[..<0], got, want))
        }
    }
}

export function test_min() {
    let s1 = [1, 2, 3, -5]
    {
        let got = slice_min(s1)
        let want = -5
        if got != want {
            panic(fmt::sprintf("_Min(%v) = %d, want %d", s1, got, want))
        }
    }
    let s2 = ["aaa", "a", "aa", "aaaa"]
    {
        let got = slice_min(s2)
        let want = "a"
        if got != want {
            panic(fmt::sprintf("_Min(%v) = %q, want %q", s2, got, want))
        }
    }
    {
        let got = slice_min(s2[..<0])
        let want = ""
        if got != want {
            panic(fmt::sprintf("_Min(%v) = %q, want %q", s2[..<0], got, want))
        }
    }
}

export function test_append() {
    let mutable s = [1, 2, 3]
    s = append(s, 4, 5, 6)
    let want = [1, 2, 3, 4, 5, 6]
    if not equal(s, want) {
        panic(fmt::sprintf("after _Append got %v, want %v", s, want))
    }
}

export function test_copy() {
    let s1 = [1, 2, 3]
    let s2 = [4, 5]
    {
        let got = copy(s1, s2)
        if got != 2 {
            panic(fmt::sprintf("_Copy returned %d, want 2", got))
        }
    }
    let want = [4, 5, 3]
    if not equal(s1, want) {
        panic(fmt::sprintf("after _Copy got %v, want %v", s1, want))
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
