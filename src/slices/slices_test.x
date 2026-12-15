// Copyright 2021 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.2 — src/slices/slices_test.x
module slices_test

import cmp
import internal.asan
import internal.msan
import internal.race
import internal.testenv
import math
import slices as .
import strings
import testing
import unsafe

let equal_int_tests: [struct { s1: [integer], s2: [integer], want: boolean }] = [struct { s1: [integer], s2: [integer], want: boolean } { s1: [1], s2: nil, want: false }, struct { s1: [integer], s2: [integer], want: boolean } { s1: ([integer])::with_length(0), s2: nil, want: true }, struct { s1: [integer], s2: [integer], want: boolean } { s1: [1, 2, 3], s2: [1, 2, 3], want: true }, struct { s1: [integer], s2: [integer], want: boolean } { s1: [1, 2, 3], s2: [1, 2, 3, 4], want: false }]

let equal_float_tests: [struct { s1: [float], s2: [float], want_equal: boolean, want_equal_nan: boolean }] = [struct { s1: [float], s2: [float], want_equal: boolean, want_equal_nan: boolean } {
    s1: ([float]) { 1, 2 },
    s2: ([float]) { 1, 2 },
    want_equal: true,
    want_equal_nan: true,
}, struct { s1: [float], s2: [float], want_equal: boolean, want_equal_nan: boolean } {
    s1: ([float]) { 1, 2, math::nan() },
    s2: ([float]) { 1, 2, math::nan() },
    want_equal: false,
    want_equal_nan: true,
}]

export function test_equal(mutable t: &testing::T) {
    for test in equal_int_tests {
        {
            let got = equal(test.s1, test.s2)
            if got != test.want {
                t.errorf("Equal(%v, %v) = %t, want %t", test.s1, test.s2, got, test.want)
            }
        }
    }
    for test in equal_float_tests {
        {
            let got = equal(test.s1, test.s2)
            if got != test.want_equal {
                t.errorf("Equal(%v, %v) = %t, want %t", test.s1, test.s2, got, test.want_equal)
            }
        }
    }
}

// equal_local is simply ==.
function equal_local<T: Comparable>(v1: T, v2: T) -> boolean {
    return v1 == v2
}

// equal_nan is like == except that all NaNs are equal.
function equal_nan<T: Comparable>(v1: T, v2: T) -> boolean {
    let is_nan = function(f: T) -> boolean {
        return f != f
    }
    return v1 == v2 or (is_nan(v1) and is_nan(v2))
}

// off_by_one returns true if integers v1 and v2 differ by 1.
function off_by_one(v1: integer, v2: integer) -> boolean {
    return v1 == v2 + 1 or v1 == v2 - 1
}

export function test_equal_func(mutable t: &testing::T) {
    for test in equal_int_tests {
        {
            let got = equal_func(test.s1, test.s2, equal_local<integer>)
            if got != test.want {
                t.errorf("EqualFunc(%v, %v, equal[int]) = %t, want %t", test.s1, test.s2, got, test.want)
            }
        }
    }
    for test in equal_float_tests {
        {
            let got = equal_func(test.s1, test.s2, equal_local<float>)
            if got != test.want_equal {
                t.errorf("Equal(%v, %v, equal[float64]) = %t, want %t", test.s1, test.s2, got, test.want_equal)
            }
        }
        {
            let got = equal_func(test.s1, test.s2, equal_nan<float>)
            if got != test.want_equal_nan {
                t.errorf("Equal(%v, %v, equalNaN[float64]) = %t, want %t", test.s1, test.s2, got, test.want_equal_nan)
            }
        }
    }
    let s1 = [1, 2, 3]
    let s2 = [2, 3, 4]
    if equal_func(s1, s1, off_by_one) {
        t.errorf("EqualFunc(%v, %v, offByOne) = true, want false", s1, s1)
    }
    if not equal_func(s1, s2, off_by_one) {
        t.errorf("EqualFunc(%v, %v, offByOne) = false, want true", s1, s2)
    }
    let s3 = ["a", "b", "c"]
    let s4 = ["A", "B", "C"]
    if not equal_func(s3, s4, strings::equal_fold) {
        t.errorf("EqualFunc(%v, %v, strings.EqualFold) = false, want true", s3, s4)
    }
    let cmp_int_string = function(v1: integer, v2: string) -> boolean {
        return ((v1 as character) - 1 + 'a') as string == v2
    }
    if not equal_func(s1, s3, cmp_int_string) {
        t.errorf("EqualFunc(%v, %v, cmpIntString) = false, want true", s1, s3)
    }
}

export function benchmark_equal_func_large(b: &testing::B) {
    type Large = [byte; 4 * 1024]
    let xs = ([Large])::with_length(1024)
    let ys = ([Large])::with_length(1024)
    {
        let mutable i = 0
        while i < b.n {
            _ = equal_func(xs, ys, function(x: Large, y: Large) -> boolean {
                return x == y
            })
            i += 1
        }
    }
}

let compare_int_tests: [struct { s1: [integer], s2: [integer], want: integer }] = [
    struct { s1: [integer], s2: [integer], want: integer } { s1: [1], s2: [1], want: 0 },
    struct { s1: [integer], s2: [integer], want: integer } { s1: [1], s2: ([integer])::with_length(0), want: 1 },
    struct { s1: [integer], s2: [integer], want: integer } { s1: ([integer])::with_length(0), s2: [1], want: -1 },
    struct { s1: [integer], s2: [integer], want: integer } { s1: ([integer])::with_length(0), s2: ([integer])::with_length(0), want: 0 },
    struct { s1: [integer], s2: [integer], want: integer } { s1: [1, 2, 3], s2: [1, 2, 3], want: 0 },
    struct { s1: [integer], s2: [integer], want: integer } { s1: [1, 2, 3], s2: [1, 2, 3, 4], want: -1 },
    struct { s1: [integer], s2: [integer], want: integer } { s1: [1, 2, 3, 4], s2: [1, 2, 3], want: +1 },
    struct { s1: [integer], s2: [integer], want: integer } { s1: [1, 2, 3], s2: [1, 4, 3], want: -1 },
    struct { s1: [integer], s2: [integer], want: integer } { s1: [1, 4, 3], s2: [1, 2, 3], want: +1 },
    struct { s1: [integer], s2: [integer], want: integer } { s1: [1, 4, 3], s2: [1, 2, 3, 8, 9], want: +1 }
]

let compare_float_tests: [struct { s1: [float], s2: [float], want: integer }] = [
    struct { s1: [float], s2: [float], want: integer } { s1: ([float])::with_length(0), s2: ([float])::with_length(0), want: 0 },
    struct { s1: [float], s2: [float], want: integer } { s1: ([float]) { 1 }, s2: ([float]) { 1 }, want: 0 },
    struct { s1: [float], s2: [float], want: integer } { s1: ([float]) { math::nan() }, s2: ([float]) { math::nan() }, want: 0 },
    struct { s1: [float], s2: [float], want: integer } { s1: ([float]) { 1, 2, math::nan() }, s2: ([float]) { 1, 2, math::nan() }, want: 0 },
    struct { s1: [float], s2: [float], want: integer } { s1: ([float]) { 1, math::nan(), 3 }, s2: ([float]) { 1, math::nan(), 4 }, want: -1 },
    struct { s1: [float], s2: [float], want: integer } { s1: ([float]) { 1, math::nan(), 3 }, s2: ([float]) { 1, 2, 4 }, want: -1 },
    struct { s1: [float], s2: [float], want: integer } { s1: ([float]) { 1, math::nan(), 3 }, s2: ([float]) { 1, 2, math::nan() }, want: -1 },
    struct { s1: [float], s2: [float], want: integer } { s1: ([float]) { 1, 2, 3 }, s2: ([float]) { 1, 2, math::nan() }, want: +1 },
    struct { s1: [float], s2: [float], want: integer } { s1: ([float]) { 1, 2, 3 }, s2: ([float]) { 1, math::nan(), 3 }, want: +1 },
    struct { s1: [float], s2: [float], want: integer } { s1: ([float]) { 1, math::nan(), 3, 4 }, s2: ([float]) { 1, 2, math::nan() }, want: -1 }
]

export function test_compare(mutable t: &testing::T) {
    let int_want = function(want: boolean) -> string {
        if want {
            return "0"
        }
        return "!= 0"
    }
    for test in equal_int_tests {
        {
            let got = compare(test.s1, test.s2)
            if (got == 0) != test.want {
                t.errorf("Compare(%v, %v) = %d, want %s", test.s1, test.s2, got, int_want(test.want))
            }
        }
    }
    for test in equal_float_tests {
        {
            let got = compare(test.s1, test.s2)
            if (got == 0) != test.want_equal_nan {
                t.errorf("Compare(%v, %v) = %d, want %s", test.s1, test.s2, got, int_want(test.want_equal_nan))
            }
        }
    }
    for test in compare_int_tests {
        {
            let got = compare(test.s1, test.s2)
            if got != test.want {
                t.errorf("Compare(%v, %v) = %d, want %d", test.s1, test.s2, got, test.want)
            }
        }
    }
    for test in compare_float_tests {
        {
            let got = compare(test.s1, test.s2)
            if got != test.want {
                t.errorf("Compare(%v, %v) = %d, want %d", test.s1, test.s2, got, test.want)
            }
        }
    }
}

function equal_to_cmp<T: Comparable>(eq: (T, T) -> boolean) -> (T, T) -> integer {
    return function(v1: T, v2: T) -> integer {
        if eq(v1, v2) {
            return 0
        }
        return 1
    }
}

export function test_compare_func(mutable t: &testing::T) {
    let int_want = function(want: boolean) -> string {
        if want {
            return "0"
        }
        return "!= 0"
    }
    for test in equal_int_tests {
        {
            let got = compare_func(test.s1, test.s2, equal_to_cmp(equal_local<integer>))
            if (got == 0) != test.want {
                t.errorf("CompareFunc(%v, %v, equalToCmp(equal[int])) = %d, want %s", test.s1, test.s2, got, int_want(test.want))
            }
        }
    }
    for test in equal_float_tests {
        {
            let got = compare_func(test.s1, test.s2, equal_to_cmp(equal_local<float>))
            if (got == 0) != test.want_equal {
                t.errorf("CompareFunc(%v, %v, equalToCmp(equal[float64])) = %d, want %s", test.s1, test.s2, got, int_want(test.want_equal))
            }
        }
    }
    for test in compare_int_tests {
        {
            let got = compare_func(test.s1, test.s2, cmp::compare<integer>)
            if got != test.want {
                t.errorf("CompareFunc(%v, %v, cmp[int]) = %d, want %d", test.s1, test.s2, got, test.want)
            }
        }
    }
    for test in compare_float_tests {
        {
            let got = compare_func(test.s1, test.s2, cmp::compare<float>)
            if got != test.want {
                t.errorf("CompareFunc(%v, %v, cmp[float64]) = %d, want %d", test.s1, test.s2, got, test.want)
            }
        }
    }
    let s1 = [1, 2, 3]
    let s2 = [2, 3, 4]
    {
        let got = compare_func(s1, s2, equal_to_cmp(off_by_one))
        if got != 0 {
            t.errorf("CompareFunc(%v, %v, offByOne) = %d, want 0", s1, s2, got)
        }
    }
    let s3 = ["a", "b", "c"]
    let s4 = ["A", "B", "C"]
    {
        let got = compare_func(s3, s4, strings::compare)
        if got != 1 {
            t.errorf("CompareFunc(%v, %v, strings.Compare) = %d, want 1", s3, s4, got)
        }
    }
    let compare_lower = function(v1: string, v2: string) -> integer {
        return strings::compare(strings::to_lower(v1), strings::to_lower(v2))
    }
    {
        let got = compare_func(s3, s4, compare_lower)
        if got != 0 {
            t.errorf("CompareFunc(%v, %v, compareLower) = %d, want 0", s3, s4, got)
        }
    }
    let cmp_int_string = function(v1: integer, v2: string) -> integer {
        return strings::compare(((v1 as character) - 1 + 'a') as string, v2)
    }
    {
        let got = compare_func(s1, s3, cmp_int_string)
        if got != 0 {
            t.errorf("CompareFunc(%v, %v, cmpIntString) = %d, want 0", s1, s3, got)
        }
    }
}

let index_tests: [struct { s: [integer], v: integer, want: integer }] = [
    struct { s: [integer], v: integer, want: integer } { s: nil, v: 0, want: -1 },
    struct { s: [integer], v: integer, want: integer } { s: ([integer])::with_length(0), v: 0, want: -1 },
    struct { s: [integer], v: integer, want: integer } { s: [1, 2, 3], v: 2, want: 1 },
    struct { s: [integer], v: integer, want: integer } { s: [1, 2, 2, 3], v: 2, want: 1 },
    struct { s: [integer], v: integer, want: integer } { s: [1, 2, 3, 2], v: 2, want: 1 }
]

export function test_index(mutable t: &testing::T) {
    for test in index_tests {
        {
            let got = index(test.s, test.v)
            if got != test.want {
                t.errorf("Index(%v, %v) = %d, want %d", test.s, test.v, got, test.want)
            }
        }
    }
}

function equal_to_index<T>(f: (T, T) -> boolean, v1: T) -> (T) -> boolean {
    return function(v2: T) -> boolean {
        return f(v1, v2)
    }
}

export function benchmark_index_large(b: &testing::B) {
    type Large = [byte; 4 * 1024]
    let ss = ([Large])::with_length(1024)
    {
        let mutable i = 0
        while i < b.n {
            _ = index(ss, Large { 1 })
            i += 1
        }
    }
}

export function test_index_func(mutable t: &testing::T) {
    for test in index_tests {
        {
            let got = index_func(test.s, equal_to_index(equal_local<integer>, test.v))
            if got != test.want {
                t.errorf("IndexFunc(%v, equalToIndex(equal[int], %v)) = %d, want %d", test.s, test.v, got, test.want)
            }
        }
    }
    let s1 = ["hi", "HI"]
    {
        let got = index_func(s1, equal_to_index(equal_local<string>, "HI"))
        if got != 1 {
            t.errorf("IndexFunc(%v, equalToIndex(equal[string], %q)) = %d, want %d", s1, "HI", got, 1)
        }
    }
    {
        let got = index_func(s1, equal_to_index(strings::equal_fold, "HI"))
        if got != 0 {
            t.errorf("IndexFunc(%v, equalToIndex(strings.EqualFold, %q)) = %d, want %d", s1, "HI", got, 0)
        }
    }
}

export function benchmark_index_func_large(b: &testing::B) {
    type Large = [byte; 4 * 1024]
    let ss = ([Large])::with_length(1024)
    {
        let mutable i = 0
        while i < b.n {
            _ = index_func(ss, function(e: Large) -> boolean {
                return e == Large { 1 }
            })
            i += 1
        }
    }
}

export function test_contains(mutable t: &testing::T) {
    for test in index_tests {
        {
            let got = contains(test.s, test.v)
            if got != (test.want != -1) {
                t.errorf("Contains(%v, %v) = %t, want %t", test.s, test.v, got, test.want != -1)
            }
        }
    }
}

export function test_contains_func(mutable t: &testing::T) {
    for test in index_tests {
        {
            let got = contains_func(test.s, equal_to_index(equal_local<integer>, test.v))
            if got != (test.want != -1) {
                t.errorf("ContainsFunc(%v, equalToIndex(equal[int], %v)) = %t, want %t", test.s, test.v, got, test.want != -1)
            }
        }
    }
    let s1 = ["hi", "HI"]
    {
        let got = contains_func(s1, equal_to_index(equal_local<string>, "HI"))
        if got != true {
            t.errorf("ContainsFunc(%v, equalToContains(equal[string], %q)) = %t, want %t", s1, "HI", got, true)
        }
    }
    {
        let got = contains_func(s1, equal_to_index(equal_local<string>, "hI"))
        if got != false {
            t.errorf("ContainsFunc(%v, equalToContains(strings.EqualFold, %q)) = %t, want %t", s1, "hI", got, false)
        }
    }
    {
        let got = contains_func(s1, equal_to_index(strings::equal_fold, "hI"))
        if got != true {
            t.errorf("ContainsFunc(%v, equalToContains(strings.EqualFold, %q)) = %t, want %t", s1, "hI", got, true)
        }
    }
}

let insert_tests: [struct { s: [integer], i: integer, add: [integer], want: [integer] }] = [struct { s: [integer], i: integer, add: [integer], want: [integer] } {
    s: [1, 2, 3],
    i: 0,
    add: [4],
    want: [4, 1, 2, 3],
}, struct { s: [integer], i: integer, add: [integer], want: [integer] } {
    s: [1, 2, 3],
    i: 1,
    add: [4],
    want: [1, 4, 2, 3],
}, struct { s: [integer], i: integer, add: [integer], want: [integer] } {
    s: [1, 2, 3],
    i: 3,
    add: [4],
    want: [1, 2, 3, 4],
}, struct { s: [integer], i: integer, add: [integer], want: [integer] } {
    s: [1, 2, 3],
    i: 2,
    add: [4, 5],
    want: [1, 2, 4, 5, 3],
}]

export function test_insert(mutable t: &testing::T) {
    let s = [1, 2, 3]
    {
        let got = insert(s, 0)
        if not equal(got, s) {
            t.errorf("Insert(%v, 0) = %v, want %v", s, got, s)
        }
    }
    for test in insert_tests {
        let copy = clone(test.s)
        {
            let got = insert(copy, test.i, test.add...)
            if not equal(got, test.want) {
                t.errorf("Insert(%v, %d, %v...) = %v, want %v", test.s, test.i, test.add, got, test.want)
            }
        }
    }
    if not testenv::optimization_off() and not race::ENABLED and not asan::ENABLED and not msan::ENABLED {
        // Allocations should be amortized.
        const COUNT = 50
        let n = testing::allocs_per_run(10, function() {
            let mutable s = [1, 2, 3]
            {
                let mutable i = 0
                while i < COUNT {
                    s = insert(s, 0, 1)
                    i += 1
                }
            }
        })
        if n > COUNT / 2 {
            t.errorf("too many allocations inserting %d elements: got %v, want less than %d", COUNT, n, COUNT / 2)
        }
    }
}

export function test_insert_overlap(mutable t: &testing::T) {
    const N = 10
    let mutable a = ([integer])::with_length(N)
    let mutable want = ([integer])::with_length(2 * N)
    {
        let mutable n = 0
        while n <= N {
            {
                let mutable i = 0
                while i <= n {
                    {
                        let mutable x = 0
                        while x <= N {
                            {
                                let mutable y = x
                                while y <= N {
                                    {
                                        let mutable k = 0
                                        while k < N {
                                            a[k] = k
                                            k += 1
                                        }
                                    }
                                    want = want[..<0]
                                    want = want.extend(a[..<i])
                                    want = want.extend(a[x..<y])
                                    want = want.extend(a[i..<n])
                                    let got = insert(a[..<n], i, a[x..<y]...)
                                    if not equal(got, want) {
                                        t.errorf("Insert with overlap failed n=%d i=%d x=%d y=%d, got %v want %v", n, i, x, y, got, want)
                                    }
                                    y += 1
                                }
                            }
                            x += 1
                        }
                    }
                    i += 1
                }
            }
            n += 1
        }
    }
}

export function test_insert_panics(mutable t: &testing::T) {
    let a = ([integer; 3])::zero()
    let b = ([integer; 1])::zero()
    for test in (([struct { name: string, s: [integer], i: integer, v: [integer] }]) { struct { name: string, s: [integer], i: integer, v: [integer] } {
        name: "with negative index",
        s: a[..<1].clip(),
        i: -1,
        v: nil,
    }, struct { name: string, s: [integer], i: integer, v: [integer] } {
        name: "with out-of-bounds index and > cap",
        s: a[..<1].clip(),
        i: 2,
        v: nil,
    }, struct { name: string, s: [integer], i: integer, v: [integer] } {
        name: "with out-of-bounds index and = cap",
        s: a[..<1].with_max_capacity(2),
        i: 2,
        v: nil,
    }, struct { name: string, s: [integer], i: integer, v: [integer] } {
        name: "with out-of-bounds index and < cap",
        s: a[..<1].with_max_capacity(3),
        i: 2,
        v: nil,
    }, struct { name: string, s: [integer], i: integer, v: [integer] } {
        name: "with negative index",
        s: a[..<1].clip(),
        i: -1,
        v: b[..],
    }, struct { name: string, s: [integer], i: integer, v: [integer] } {
        name: "with out-of-bounds index and > cap",
        s: a[..<1].clip(),
        i: 2,
        v: b[..],
    }, struct { name: string, s: [integer], i: integer, v: [integer] } {
        name: "with out-of-bounds index and = cap",
        s: a[..<1].with_max_capacity(2),
        i: 2,
        v: b[..],
    }, struct { name: string, s: [integer], i: integer, v: [integer] } {
        name: "with out-of-bounds index and < cap",
        s: a[..<1].with_max_capacity(3),
        i: 2,
        v: b[..],
    } }) {
        if not panics(function() {
            _ = insert(test.s, test.i, test.v...)
        }) {
            t.errorf("Insert %s: got no panic, want panic", test.name)
        }
    }
}

let delete_tests: [struct { s: [integer], i: integer, j: integer, want: [integer] }] = [struct { s: [integer], i: integer, j: integer, want: [integer] } { s: [1, 2, 3], i: 0, j: 0, want: [1, 2, 3] }, struct { s: [integer], i: integer, j: integer, want: [integer] } { s: [1, 2, 3], i: 0, j: 1, want: [2, 3] }, struct { s: [integer], i: integer, j: integer, want: [integer] } { s: [1, 2, 3], i: 3, j: 3, want: [1, 2, 3] }, struct { s: [integer], i: integer, j: integer, want: [integer] } { s: [1, 2, 3], i: 0, j: 2, want: [3] }, struct { s: [integer], i: integer, j: integer, want: [integer] } {
    s: [1, 2, 3],
    i: 0,
    j: 3,
    want: ([integer])::with_length(0),
}]

export function test_delete(mutable t: &testing::T) {
    for test in delete_tests {
        let copy = clone(test.s)
        {
            let got = delete(copy, test.i, test.j)
            if not equal(got, test.want) {
                t.errorf("Delete(%v, %d, %d) = %v, want %v", test.s, test.i, test.j, got, test.want)
            }
        }
    }
}

let delete_func_tests: [struct { s: [integer], fn: (integer) -> boolean, want: [integer] }] = [struct { s: [integer], fn: (integer) -> boolean, want: [integer] } { s: nil, fn: function(_: integer) -> boolean {
    return true
}, want: nil }, struct { s: [integer], fn: (integer) -> boolean, want: [integer] } { s: [1, 2, 3], fn: function(_: integer) -> boolean {
    return true
}, want: nil }, struct { s: [integer], fn: (integer) -> boolean, want: [integer] } { s: [1, 2, 3], fn: function(_: integer) -> boolean {
    return false
}, want: [1, 2, 3] }, struct { s: [integer], fn: (integer) -> boolean, want: [integer] } { s: [1, 2, 3], fn: function(i: integer) -> boolean {
    return i > 2
}, want: [1, 2] }, struct { s: [integer], fn: (integer) -> boolean, want: [integer] } { s: [1, 2, 3], fn: function(i: integer) -> boolean {
    return i < 2
}, want: [2, 3] }, struct { s: [integer], fn: (integer) -> boolean, want: [integer] } { s: [10, 2, 30], fn: function(i: integer) -> boolean {
    return i >= 10
}, want: [2] }]

export function test_delete_func(mutable t: &testing::T) {
    for (i, test) in delete_func_tests {
        let copy = clone(test.s)
        {
            let got = delete_func(copy, test.fn)
            if not equal(got, test.want) {
                t.errorf("DeleteFunc case %d: got %v, want %v", i, got, test.want)
            }
        }
    }
}

function panics(f: () -> unit) -> (mutable b: boolean) {
    defer function() {
        {
            let x = recover()
            if x != nil {
                b = true
            }
        }
    }()
    f()
    return false
}

export function test_delete_panics(mutable t: &testing::T) {
    let mutable s = [0, 1, 2, 3, 4]
    s = s[0..<2]
    _ = s[0..<4]
    for test in (([struct { name: string, s: [integer], i: integer, j: integer }]) { struct { name: string, s: [integer], i: integer, j: integer } {
        name: "with negative first index",
        s: [42],
        i: -2,
        j: 1,
    }, struct { name: string, s: [integer], i: integer, j: integer } {
        name: "with negative second index",
        s: [42],
        i: 1,
        j: -1,
    }, struct { name: string, s: [integer], i: integer, j: integer } {
        name: "with out-of-bounds first index",
        s: [42],
        i: 2,
        j: 3,
    }, struct { name: string, s: [integer], i: integer, j: integer } {
        name: "with out-of-bounds second index",
        s: [42],
        i: 0,
        j: 2,
    }, struct { name: string, s: [integer], i: integer, j: integer } {
        name: "with out-of-bounds both indexes",
        s: [42],
        i: 2,
        j: 2,
    }, struct { name: string, s: [integer], i: integer, j: integer } { name: "with invalid i>j", s: [42], i: 1, j: 0 }, struct { name: string, s: [integer], i: integer, j: integer } {
        name: "s[i:j] is valid and j > len(s)",
        s: s,
        i: 0,
        j: 4,
    }, struct { name: string, s: [integer], i: integer, j: integer } {
        name: "s[i:j] is valid and i == j > len(s)",
        s: s,
        i: 3,
        j: 3,
    } }) {
        if not panics(function() {
            _ = delete(test.s, test.i, test.j)
        }) {
            t.errorf("Delete %s: got no panic, want panic", test.name)
        }
    }
}

export function test_delete_clear_tail(mutable t: &testing::T) {
    let mem: [&integer] = [
        &integer::zero(), &integer::zero(), &integer::zero(), &integer::zero(), &integer::zero(),
        &integer::zero()
    ]
    let mutable s = mem[0..<5]
    s = delete(s, 2, 4)
    if mem[3] != nil or mem[4] != nil {
        t.errorf("Delete: want nil discarded elements, got %v, %v", mem[3], mem[4])
    }
    if mem[5] == nil {
        t.errorf("Delete: want unchanged elements beyond original len, got nil")
    }
}

export function test_delete_func_clear_tail(mutable t: &testing::T) {
    let mutable mem: [&integer] = [
        &integer::zero(), &integer::zero(), &integer::zero(), &integer::zero(), &integer::zero(),
        &integer::zero()
    ]
    (*mem[2], *mem[3]) = (42, 42)
    let mutable s = mem[0..<5]
    s = delete_func(s, function(i: &integer) -> boolean {
        return i != nil and *i == 42
    })
    if mem[3] != nil or mem[4] != nil {
        t.errorf("DeleteFunc: want nil discarded elements, got %v, %v", mem[3], mem[4])
    }
    if mem[5] == nil {
        t.errorf("DeleteFunc: want unchanged elements beyond original len, got nil")
    }
}

export function test_clone(mutable t: &testing::T) {
    let mutable s1 = [1, 2, 3]
    let s2 = clone(s1)
    if not equal(s1, s2) {
        t.errorf("Clone(%v) = %v, want %v", s1, s2, s1)
    }
    s1[0] = 4
    let want = [1, 2, 3]
    if not equal(s2, want) {
        t.errorf("Clone(%v) changed unexpectedly to %v", want, s2)
    }
    {
        let got = clone(nil as [integer])
        if got != nil {
            t.errorf("Clone(nil) = %#v, want nil", got)
        }
    }
    {
        let got = clone(s1[..<0])
        if got == nil or got.length() != 0 {
            t.errorf("Clone(%v) = %#v, want %#v", s1[..<0], got, s1[..<0])
        }
    }
}

let compact_tests: [struct { name: string, s: [integer], want: [integer] }] = [
    struct { name: string, s: [integer], want: [integer] } { name: "nil", s: nil, want: nil },
    struct { name: string, s: [integer], want: [integer] } { name: "one", s: [1], want: [1] },
    struct { name: string, s: [integer], want: [integer] } { name: "sorted", s: [1, 2, 3], want: [1, 2, 3] },
    struct { name: string, s: [integer], want: [integer] } { name: "2 items", s: [1, 1, 2], want: [1, 2] },
    struct { name: string, s: [integer], want: [integer] } { name: "unsorted", s: [1, 2, 1], want: [1, 2, 1] },
    struct { name: string, s: [integer], want: [integer] } { name: "many", s: [1, 2, 2, 3, 3, 4], want: [1, 2, 3, 4] }
]

export function test_compact(mutable t: &testing::T) {
    for test in compact_tests {
        let copy = clone(test.s)
        {
            let got = compact(copy)
            if not equal(got, test.want) {
                t.errorf("Compact(%v) = %v, want %v", test.s, got, test.want)
            }
        }
    }
}

export function benchmark_compact(mutable b: &testing::B) {
    for c in compact_tests {
        b.run(c.name, function(b: &testing::B) {
            let mutable ss = ([integer])::with_capacity(64)
            {
                let mutable k = 0
                while k < b.n {
                    ss = ss[..<0]
                    ss = ss.extend(c.s)
                    _ = compact(ss)
                    k += 1
                }
            }
        })
    }
}

export function benchmark_compact_large(mutable b: &testing::B) {
    type Large = [integer; 16]
    const N = 1024
    b.run("all_dup", function(mutable b: &testing::B) {
        let ss = ([Large])::with_length(N)
        b.reset_timer()
        {
            let mutable i = 0
            while i < b.n {
                _ = compact(ss)
                i += 1
            }
        }
    })
    b.run("no_dup", function(mutable b: &testing::B) {
        let mutable ss = ([Large])::with_length(N)
        for i in 0..<ss.length() {
            ss[i][0] = i
        }
        b.reset_timer()
        {
            let mutable i = 0
            while i < b.n {
                _ = compact(ss)
                i += 1
            }
        }
    })
}

export function test_compact_func(mutable t: &testing::T) {
    for test in compact_tests {
        let copy = clone(test.s)
        {
            let got = compact_func(copy, equal_local<integer>)
            if not equal(got, test.want) {
                t.errorf("CompactFunc(%v, equal[int]) = %v, want %v", test.s, got, test.want)
            }
        }
    }
    let s1 = ["a", "a", "A", "B", "b"]
    let copy = clone(s1)
    let want = ["a", "B"]
    {
        let got = compact_func(copy, strings::equal_fold)
        if not equal(got, want) {
            t.errorf("CompactFunc(%v, strings.EqualFold) = %v, want %v", s1, got, want)
        }
    }
}

export function test_compact_clear_tail(mutable t: &testing::T) {
    let mutable one = 1
    let mutable two = 2
    let mutable three = 3
    let mutable four = 4
    let mem: [&integer] = [&one, &one, &two, &two, &three, &four]
    let mutable s = mem[0..<5]
    let copy = clone(s)
    s = compact(s)
    {
        let want: [&integer] = [&one, &two, &three]
        if not equal(s, want) {
            t.errorf("Compact(%v) = %v, want %v", copy, s, want)
        }
    }
    if mem[3] != nil or mem[4] != nil {
        t.errorf("Compact: want nil discarded elements, got %v, %v", mem[3], mem[4])
    }
    if mem[5] != &four {
        t.errorf("Compact: want unchanged element beyond original len, got %v", mem[5])
    }
}

export function test_compact_func_clear_tail(mutable t: &testing::T) {
    let mutable a = 1
    let mutable b = 1
    let mutable c = 2
    let mutable d = 2
    let mutable e = 3
    let mutable f = 4
    let mem: [&integer] = [&a, &b, &c, &d, &e, &f]
    let mutable s = mem[0..<5]
    let copy = clone(s)
    s = compact_func(s, function(x: &integer, y: &integer) -> boolean {
        if x == nil or y == nil {
            return x == y
        }
        return *x == *y
    })
    {
        let want: [&integer] = [&a, &c, &e]
        if not equal(s, want) {
            t.errorf("CompactFunc(%v) = %v, want %v", copy, s, want)
        }
    }
    if mem[3] != nil or mem[4] != nil {
        t.errorf("CompactFunc: want nil discarded elements, got %v, %v", mem[3], mem[4])
    }
    if mem[5] != &f {
        t.errorf("CompactFunc: want unchanged elements beyond original len, got %v", mem[5])
    }
}

export function benchmark_compact_func(mutable b: &testing::B) {
    for c in compact_tests {
        b.run(c.name, function(b: &testing::B) {
            let mutable ss = ([integer])::with_capacity(64)
            {
                let mutable k = 0
                while k < b.n {
                    ss = ss[..<0]
                    ss = ss.extend(c.s)
                    _ = compact_func(ss, function(a: integer, b: integer) -> boolean {
                        return a == b
                    })
                    k += 1
                }
            }
        })
    }
}

export function benchmark_compact_func_large(mutable b: &testing::B) {
    alias Element = integer
    const N = 1024 * 1024
    b.run("all_dup", function(mutable b: &testing::B) {
        let ss = ([Element])::with_length(N)
        b.reset_timer()
        {
            let mutable i = 0
            while i < b.n {
                _ = compact_func(ss, function(a: Element, b: Element) -> boolean {
                    return a == b
                })
                i += 1
            }
        }
    })
    b.run("no_dup", function(mutable b: &testing::B) {
        let mutable ss = ([Element])::with_length(N)
        for i in 0..<ss.length() {
            ss[i] = i
        }
        b.reset_timer()
        {
            let mutable i = 0
            while i < b.n {
                _ = compact_func(ss, function(a: Element, b: Element) -> boolean {
                    return a == b
                })
                i += 1
            }
        }
    })
}

export function test_grow(mutable t: &testing::T) {
    let s1 = [1, 2, 3]
    let mutable copy = clone(s1)
    let s2 = grow(copy, 1000)
    if not equal(s1, s2) {
        t.errorf("Grow(%v) = %v, want %v", s1, s2, s1)
    }
    if s2.capacity() < 1000 + s1.length() {
        t.errorf("after Grow(%v) cap = %d, want >= %d", s1, s2.capacity(), 1000 + s1.length())
    }
    copy = clone(s1)
    let mutable s3 = grow(copy[..<1], 2)[..<3]
    if not equal(s1, s3) {
        t.errorf("Grow should not mutate elements between length and capacity")
    }
    s3 = grow(copy[..<1], 1000)[..<3]
    if not equal(s1, s3) {
        t.errorf("Grow should not mutate elements between length and capacity")
    }
    {
        let n = testing::allocs_per_run(100, function() {
            _ = grow(s2, s2.capacity() - s2.length())
        })
        if n != 0 {
            t.errorf("Grow should not allocate when given sufficient capacity; allocated %v times", n)
        }
    }
    {
        let n = testing::allocs_per_run(100, function() {
            _ = grow(s2, s2.capacity() - s2.length() + 1)
        })
        if n != 1 {
            let mutable errorf = t.errorf
            if race::ENABLED or msan::ENABLED or asan::ENABLED or testenv::optimization_off() {
                errorf = t.logf
            }
            errorf("Grow should allocate once when given insufficient capacity; allocated %v times", n)
        }
    }
    let mutable got_panic: boolean = false
    function() {
        defer function() {
            got_panic = recover() != nil
        }()
        _ = grow(s1, -1)
    }()
    if not got_panic {
        t.errorf("Grow(-1) did not panic; expected a panic")
    }
}

export function test_clip(mutable t: &testing::T) {
    let s1 = ([integer]) { 1, 2, 3, 4, 5, 6 }[..<3]
    let orig = clone(s1)
    if s1.length() != 3 {
        t.errorf("len(%v) = %d, want 3", s1, s1.length())
    }
    if s1.capacity() < 6 {
        t.errorf("cap(%v[:3]) = %d, want >= 6", orig, s1.capacity())
    }
    let s2 = clip(s1)
    if not equal(s1, s2) {
        t.errorf("Clip(%v) = %v, want %v", s1, s2, s1)
    }
    if s2.capacity() != 3 {
        t.errorf("cap(Clip(%v)) = %d, want 3", orig, s2.capacity())
    }
}

export function test_reverse(mutable t: &testing::T) {
    let even = [3, 1, 4, 1, 5, 9]
    reverse(even)
    {
        let want = [9, 5, 1, 4, 1, 3]
        if not equal(even, want) {
            t.errorf("Reverse(even) = %v, want %v", even, want)
        }
    }
    let odd = [3, 1, 4, 1, 5, 9, 2]
    reverse(odd)
    {
        let want = [2, 9, 5, 1, 4, 1, 3]
        if not equal(odd, want) {
            t.errorf("Reverse(odd) = %v, want %v", odd, want)
        }
    }
    let words = strings::fields("one two three")
    reverse(words)
    {
        let want = strings::fields("three two one")
        if not equal(words, want) {
            t.errorf("Reverse(words) = %v, want %v", words, want)
        }
    }
    let singleton = ["one"]
    reverse(singleton)
    {
        let want = ["one"]
        if not equal(singleton, want) {
            t.errorf("Reverse(singleton) = %v, want %v", singleton, want)
        }
    }
    reverse<[string]>(nil)
}

// naive_replace is a baseline implementation to the Replace function.
function naive_replace<S: [E], E>(mutable s: S, i: integer, j: integer, v: [E]...) -> S {
    s = delete(s, i, j)
    s = insert(s, i, v...)
    return s
}

export function test_replace(mutable t: &testing::T) {
    for test in (([struct { s: [integer], v: [integer], i: integer, j: integer }]) { struct { s: [integer], v: [integer], i: integer, j: integer } {}, struct { s: [integer], v: [integer], i: integer, j: integer } { s: [1, 2, 3, 4], v: [5], i: 1, j: 2 }, struct { s: [integer], v: [integer], i: integer, j: integer } { s: [1, 2, 3, 4], v: [5, 6, 7, 8], i: 1, j: 2 }, struct { s: [integer], v: [integer], i: integer, j: integer } {
        s: function() -> [integer] {
            let mutable s = ([integer])::with_length_and_capacity(3, 20)
            s[0] = 0
            s[1] = 1
            s[2] = 2
            return s
        }(),
        v: [3, 4, 5, 6, 7],
        i: 0,
        j: 1,
    } }) {
        let ss = clone(test.s)
        let vv = clone(test.v)
        let want = naive_replace(ss, test.i, test.j, vv...)
        let got = replace(test.s, test.i, test.j, test.v...)
        if not equal(got, want) {
            t.errorf("Replace(%v, %v, %v, %v) = %v, want %v", test.s, test.i, test.j, test.v, got, want)
        }
    }
}

export function test_replace_panics(mutable t: &testing::T) {
    let mutable s = [0, 1, 2, 3, 4]
    s = s[0..<2]
    _ = s[0..<4]
    for test in (([struct { name: string, s: [integer], v: [integer], i: integer, j: integer }]) { struct { name: string, s: [integer], v: [integer], i: integer, j: integer } {
        name: "indexes out of order",
        s: [1, 2],
        v: [3],
        i: 2,
        j: 1,
    }, struct { name: string, s: [integer], v: [integer], i: integer, j: integer } {
        name: "large index",
        s: [1, 2],
        v: [3],
        i: 1,
        j: 10,
    }, struct { name: string, s: [integer], v: [integer], i: integer, j: integer } {
        name: "negative index",
        s: [1, 2],
        v: [3],
        i: -1,
        j: 2,
    }, struct { name: string, s: [integer], v: [integer], i: integer, j: integer } {
        name: "s[i:j] is valid and j > len(s)",
        s: s,
        v: nil,
        i: 0,
        j: 4,
    } }) {
        let ss = clone(test.s)
        let vv = clone(test.v)
        if not panics(function() {
            _ = replace(ss, test.i, test.j, vv...)
        }) {
            t.errorf("Replace %s: should have panicked", test.name)
        }
    }
}

export function test_replace_grow(mutable t: &testing::T) {
    let mutable a = 1
    let mutable b = 2
    let mutable c = 3
    let mutable d = 4
    let mutable e = 5
    let mutable f = 6
    let mem: [&integer] = [&a, &b, &c, &d, &e, &f]
    let memcopy = clone(mem)
    let mutable s = mem[0..<5]
    let copy = clone(s)
    let original = s
    let mutable z = 99
    s = replace(s, 1, 3, &z, &z, &z, &z)
    {
        let want: [&integer] = [&a, &z, &z, &z, &z, &d, &e]
        if not equal(s, want) {
            t.errorf("Replace(%v, 1, 3, %v, %v, %v, %v) = %v, want %v", copy, &z, &z, &z, &z, s, want)
        }
    }
    if not equal(original, copy) {
        t.errorf("original slice has changed, got %v, want %v", original, copy)
    }
    if not equal(mem, memcopy) {
        t.errorf("original backing memory has changed, got %v, want %v", mem, memcopy)
    }
}

export function test_replace_clear_tail(mutable t: &testing::T) {
    let mutable a = 1
    let mutable b = 2
    let mutable c = 3
    let mutable d = 4
    let mutable e = 5
    let mutable f = 6
    let mem: [&integer] = [&a, &b, &c, &d, &e, &f]
    let mutable s = mem[0..<5]
    let copy = clone(s)
    let mutable y = 8
    let mutable z = 9
    s = replace(s, 1, 4, &y, &z)
    {
        let want: [&integer] = [&a, &y, &z, &e]
        if not equal(s, want) {
            t.errorf("Replace(%v) = %v, want %v", copy, s, want)
        }
    }
    if mem[4] != nil {
        t.errorf("Replace: want nil discarded element, got %v", mem[4])
    }
    if mem[5] != &f {
        t.errorf("Replace: want unchanged elements beyond original len, got %v", mem[5])
    }
}

export function test_replace_overlap(mutable t: &testing::T) {
    const N = 10
    let mutable a = ([integer])::with_length(N)
    let mutable want = ([integer])::with_length(2 * N)
    {
        let mutable n = 0
        while n <= N {
            {
                let mutable i = 0
                while i <= n {
                    {
                        let mutable j = i
                        while j <= n {
                            {
                                let mutable x = 0
                                while x <= N {
                                    {
                                        let mutable y = x
                                        while y <= N {
                                            {
                                                let mutable k = 0
                                                while k < N {
                                                    a[k] = k
                                                    k += 1
                                                }
                                            }
                                            want = want[..<0]
                                            want = want.extend(a[..<i])
                                            want = want.extend(a[x..<y])
                                            want = want.extend(a[j..<n])
                                            let got = replace(a[..<n], i, j, a[x..<y]...)
                                            if not equal(got, want) {
                                                t.errorf("Insert with overlap failed n=%d i=%d j=%d x=%d y=%d, got %v want %v", n, i, j, x, y, got, want)
                                            }
                                            y += 1
                                        }
                                    }
                                    x += 1
                                }
                            }
                            j += 1
                        }
                    }
                    i += 1
                }
            }
            n += 1
        }
    }
}

export function test_replace_end_clear_tail(mutable t: &testing::T) {
    let mutable s = [11, 22, 33]
    let v = [99]
    let i = 1
    let j = 3
    s = replace(s, i, j, v...)
    let x = s[..<3][2]
    {
        let want = 0
        if x != want {
            t.errorf("TestReplaceEndClearTail: obsolete element is %d, want %d", x, want)
        }
    }
}

export function benchmark_replace(mutable b: &testing::B) {
    let cases: [struct { name: string, s: () -> [integer], v: () -> [integer], i: integer, j: integer }] = [struct { name: string, s: () -> [integer], v: () -> [integer], i: integer, j: integer } {
        name: "fast",
        s: function() -> [integer] {
            return ([integer])::with_length(100)
        },
        v: function() -> [integer] {
            return ([integer])::with_length(20)
        },
        i: 10,
        j: 40,
    }, struct { name: string, s: () -> [integer], v: () -> [integer], i: integer, j: integer } {
        name: "slow",
        s: function() -> [integer] {
            return ([integer])::with_length(100)
        },
        v: function() -> [integer] {
            return ([integer])::with_length(20)
        },
        i: 0,
        j: 2,
    }]
    for c in cases {
        b.run("naive-" + c.name, function(b: &testing::B) {
            {
                let mutable k = 0
                while k < b.n {
                    let s = c.s()
                    let v = c.v()
                    _ = naive_replace(s, c.i, c.j, v...)
                    k += 1
                }
            }
        })
        b.run("optimized-" + c.name, function(b: &testing::B) {
            {
                let mutable k = 0
                while k < b.n {
                    let s = c.s()
                    let v = c.v()
                    _ = replace(s, c.i, c.j, v...)
                    k += 1
                }
            }
        })
    }
}

export function test_insert_growth_rate(mutable t: &testing::T) {
    let mutable b = ([byte])::with_length(1)
    let mutable max_cap = b.capacity()
    let mutable n_grow = 0
    const N = 1e6
    {
        let mutable i = 0
        while i < N {
            b = insert(b, b.length() - 1, 0)
            if b.capacity() > max_cap {
                max_cap = b.capacity()
                n_grow += 1
            }
            i += 1
        }
    }
    let want = (math::log(N) / math::log(1.25)) as integer
    if n_grow > want {
        t.errorf("too many grows. got:%d want:%d", n_grow, want)
    }
}

export function test_replace_growth_rate(mutable t: &testing::T) {
    let mutable b = ([byte])::with_length(2)
    let mutable max_cap = b.capacity()
    let mutable n_grow = 0
    const N = 1e6
    {
        let mutable i = 0
        while i < N {
            b = replace(b, b.length() - 2, b.length() - 1, 0, 0)
            if b.capacity() > max_cap {
                max_cap = b.capacity()
                n_grow += 1
            }
            i += 1
        }
    }
    let want = (math::log(N) / math::log(1.25)) as integer
    if n_grow > want {
        t.errorf("too many grows. got:%d want:%d", n_grow, want)
    }
}

function apply<T>(v: T, f: (T) -> unit) {
    f(v)
}

// Test type inference with a named slice type.
export function test_inference(mutable t: &testing::T) {
    let s1 = [1, 2, 3]
    apply(s1, reverse)
    {
        let want = [3, 2, 1]
        if not equal(s1, want) {
            t.errorf("Reverse(%v) = %v, want %v", ([integer]) { 1, 2, 3 }, s1, want)
        }
    }
    type S = [integer]
    let s2 = S { 4, 5, 6 }
    apply(s2, reverse)
    {
        let want = S { 6, 5, 4 }
        if not equal(s2, want) {
            t.errorf("Reverse(%v) = %v, want %v", S { 4, 5, 6 }, s2, want)
        }
    }
}

export function test_concat(mutable t: &testing::T) {
    let cases: [struct { s: [[integer]], want: [integer] }] = [struct { s: [[integer]], want: [integer] } { s: [nil], want: nil }, struct { s: [[integer]], want: [integer] } { s: [[1]], want: [1] }, struct { s: [[integer]], want: [integer] } { s: [[1], [2]], want: [1, 2] }, struct { s: [[integer]], want: [integer] } { s: [[1], nil, [2]], want: [1, 2] }]
    for tc in cases {
        let got = concat(tc.s...)
        if not equal(tc.want, got) {
            t.errorf("Concat(%v) = %v, want %v", tc.s, got, tc.want)
        }
        let mutable sink: [integer] = nil
        let allocs = testing::allocs_per_run(5, function() {
            sink = concat(tc.s...)
        })
        _ = sink
        if allocs > 1 {
            let mutable errorf = t.errorf
            if testenv::optimization_off() or race::ENABLED or asan::ENABLED or msan::ENABLED {
                errorf = t.logf
            }
            errorf("Concat(%v) allocated %v times; want 1", tc.s, allocs)
        }
    }
}

export function test_concat_too_large(mutable t: &testing::T) {
    // Use zero length element to minimize memory in testing
    struct Void {}
    let cases: [struct { lengths: [integer], should_panic: boolean }] = [
        struct { lengths: [integer], should_panic: boolean } { lengths: [0, 0], should_panic: false },
        struct { lengths: [integer], should_panic: boolean } { lengths: [math::MAX_INT, 0], should_panic: false },
        struct { lengths: [integer], should_panic: boolean } { lengths: [0, math::MAX_INT], should_panic: false },
        struct { lengths: [integer], should_panic: boolean } { lengths: [math::MAX_INT - 1, 1], should_panic: false },
        struct { lengths: [integer], should_panic: boolean } { lengths: [math::MAX_INT - 1, 1, 1], should_panic: true },
        struct { lengths: [integer], should_panic: boolean } { lengths: [math::MAX_INT, 1], should_panic: true },
        struct { lengths: [integer], should_panic: boolean } { lengths: [math::MAX_INT, math::MAX_INT], should_panic: true }
    ]
    for tc in cases {
        let mutable r: any = nil
        let mutable ss = ([[Void]])::with_capacity(tc.lengths.length())
        for l in tc.lengths {
            let s = ([Void])::with_length(l)
            ss = ss.appending(s)
        }
        function() {
            defer function() {
                r = recover()
            }()
            _ = concat(ss...)
        }()
        {
            let did_panic = r != nil
            if did_panic != tc.should_panic {
                t.errorf("slices.Concat(lens(%v)) got panic == %v", tc.lengths, did_panic)
            }
        }
    }
}

export function test_repeat(mutable t: &testing::T) {
    for tc in (([struct { x: [integer], count: integer, want: [integer] }]) { struct { x: [integer], count: integer, want: [integer] } { x: nil as [integer], count: 0, want: ([integer])::with_length(0) }, struct { x: [integer], count: integer, want: [integer] } { x: nil as [integer], count: 1, want: ([integer])::with_length(0) }, struct { x: [integer], count: integer, want: [integer] } { x: nil as [integer], count: math::MAX_INT, want: ([integer])::with_length(0) }, struct { x: [integer], count: integer, want: [integer] } { x: ([integer])::with_length(0), count: 0, want: ([integer])::with_length(0) }, struct { x: [integer], count: integer, want: [integer] } { x: ([integer])::with_length(0), count: 1, want: ([integer])::with_length(0) }, struct { x: [integer], count: integer, want: [integer] } { x: ([integer])::with_length(0), count: math::MAX_INT, want: ([integer])::with_length(0) }, struct { x: [integer], count: integer, want: [integer] } { x: [0], count: 0, want: ([integer])::with_length(0) }, struct { x: [integer], count: integer, want: [integer] } { x: [0], count: 1, want: [0] }, struct { x: [integer], count: integer, want: [integer] } { x: [0], count: 2, want: [0, 0] }, struct { x: [integer], count: integer, want: [integer] } { x: [0], count: 3, want: [0, 0, 0] }, struct { x: [integer], count: integer, want: [integer] } { x: [0], count: 4, want: [0, 0, 0, 0] }, struct { x: [integer], count: integer, want: [integer] } { x: [0, 1], count: 0, want: ([integer])::with_length(0) }, struct { x: [integer], count: integer, want: [integer] } { x: [0, 1], count: 1, want: [0, 1] }, struct { x: [integer], count: integer, want: [integer] } { x: [0, 1], count: 2, want: [0, 1, 0, 1] }, struct { x: [integer], count: integer, want: [integer] } { x: [0, 1], count: 3, want: [0, 1, 0, 1, 0, 1] }, struct { x: [integer], count: integer, want: [integer] } { x: [0, 1], count: 4, want: [0, 1, 0, 1, 0, 1, 0, 1] }, struct { x: [integer], count: integer, want: [integer] } { x: [0, 1, 2], count: 0, want: ([integer])::with_length(0) }, struct { x: [integer], count: integer, want: [integer] } { x: [0, 1, 2], count: 1, want: [0, 1, 2] }, struct { x: [integer], count: integer, want: [integer] } { x: [0, 1, 2], count: 2, want: [0, 1, 2, 0, 1, 2] }, struct { x: [integer], count: integer, want: [integer] } { x: [0, 1, 2], count: 3, want: [0, 1, 2, 0, 1, 2, 0, 1, 2] }, struct { x: [integer], count: integer, want: [integer] } { x: [0, 1, 2], count: 4, want: [0, 1, 2, 0, 1, 2, 0, 1, 2, 0, 1, 2] } }) {
        {
            let got = repeat(tc.x, tc.count)
            if got == nil or got.capacity() != tc.want.capacity() or not equal(got, tc.want) {
                t.errorf("Repeat(%v, %v): got: %v, want: %v, (got == nil): %v, cap(got): %v, cap(want): %v", tc.x, tc.count, got, tc.want, got == nil, got.capacity(), tc.want.capacity())
            }
        }
    }
    for tc in (([struct { x: [struct {}], count: integer, want: [struct {}] }]) { struct { x: [struct {}], count: integer, want: [struct {}] } { x: ([struct {}])::with_length(math::MAX_INT / 1 - 0), count: 1, want: ([struct {}])::with_length(1 * (math::MAX_INT / 1 - 0)) }, struct { x: [struct {}], count: integer, want: [struct {}] } { x: ([struct {}])::with_length(math::MAX_INT / 2 - 1), count: 2, want: ([struct {}])::with_length(2 * (math::MAX_INT / 2 - 1)) }, struct { x: [struct {}], count: integer, want: [struct {}] } { x: ([struct {}])::with_length(math::MAX_INT / 3 - 2), count: 3, want: ([struct {}])::with_length(3 * (math::MAX_INT / 3 - 2)) }, struct { x: [struct {}], count: integer, want: [struct {}] } { x: ([struct {}])::with_length(math::MAX_INT / 4 - 3), count: 4, want: ([struct {}])::with_length(4 * (math::MAX_INT / 4 - 3)) }, struct { x: [struct {}], count: integer, want: [struct {}] } { x: ([struct {}])::with_length(math::MAX_INT / 5 - 4), count: 5, want: ([struct {}])::with_length(5 * (math::MAX_INT / 5 - 4)) }, struct { x: [struct {}], count: integer, want: [struct {}] } { x: ([struct {}])::with_length(math::MAX_INT / 6 - 5), count: 6, want: ([struct {}])::with_length(6 * (math::MAX_INT / 6 - 5)) }, struct { x: [struct {}], count: integer, want: [struct {}] } { x: ([struct {}])::with_length(math::MAX_INT / 7 - 6), count: 7, want: ([struct {}])::with_length(7 * (math::MAX_INT / 7 - 6)) }, struct { x: [struct {}], count: integer, want: [struct {}] } { x: ([struct {}])::with_length(math::MAX_INT / 8 - 7), count: 8, want: ([struct {}])::with_length(8 * (math::MAX_INT / 8 - 7)) }, struct { x: [struct {}], count: integer, want: [struct {}] } { x: ([struct {}])::with_length(math::MAX_INT / 9 - 8), count: 9, want: ([struct {}])::with_length(9 * (math::MAX_INT / 9 - 8)) } }) {
        {
            let got = repeat(tc.x, tc.count)
            if got == nil or got.length() != tc.want.length() or got.capacity() != tc.want.capacity() {
                t.errorf("Repeat(make([]struct{}, %v), %v): (got == nil): %v, len(got): %v, len(want): %v, cap(got): %v, cap(want): %v", tc.x.length(), tc.count, got == nil, got.length(), tc.want.length(), got.capacity(), tc.want.capacity())
            }
        }
    }
}

export function test_repeat_panics(mutable t: &testing::T) {
    for test in (([struct { name: string, x: [struct {}], count: integer }]) { struct { name: string, x: [struct {}], count: integer } { name: "cannot be negative", x: ([struct {}])::with_length(0), count: -1 }, struct { name: string, x: [struct {}], count: integer } { name: "the result of (len(x) * count) overflows, hi > 0", x: ([struct {}])::with_length(3), count: math::MAX_INT }, struct { name: string, x: [struct {}], count: integer } { name: "the result of (len(x) * count) overflows, lo > maxInt", x: ([struct {}])::with_length(2), count: 1 + math::MAX_INT / 2 } }) {
        if not panics(function() {
            _ = repeat(test.x, test.count)
        }) {
            t.errorf("Repeat %s: got no panic, want panic", test.name)
        }
    }
}

let mutable leak: &integer

export function test_issue68488(mutable t: &testing::T) {
    let mutable s = ([integer])::with_length(3)
    let clone_1 = clone(s[1..<1])
    when unsafe::slice_data(clone_1) is {
        &s[0] | &s[1] | &s[2] => {
            t.error("clone keeps alive s due to array overlap")
        }
    }
    leak = &s[1]
}

// This test asserts the behavior when the primary slice operand is nil.
// Some operations preserve the nilness of their operand while others
// do not, but in all cases the behavior is documented.
export function test_nilness(mutable t: &testing::T) {
    let empty_slice = ([integer])::with_length(0)
    let nil_slice = nil as [integer]
    let empty_seq = function(yield: (integer) -> boolean) {
    }
    let truth = function(_: integer) -> boolean {
        return true
    }
    let equal = function(x: integer, y: integer) -> boolean {
        panic("unreachable")
    }
    let want_nil = function(slice: [integer], cond: string) {
        if slice != nil {
            t.errorf("%s != nil", cond)
        }
    }
    let want_non_nil = function(slice: [integer], cond: string) {
        if slice == nil {
            t.errorf("%s == nil", cond)
        }
    }
    want_nil(append_seq(nil_slice, empty_seq), "AppendSeq(nil, empty)")
    want_non_nil(append_seq(empty_slice, empty_seq), "AppendSeq(nil, empty)")
    want_nil(insert(nil_slice, 0), "Insert(nil, 0)")
    want_non_nil(insert(empty_slice, 0), "Insert(empty, 0)")
    want_nil(delete(nil_slice, 0, 0), "Delete(nil, 0, 0)")
    want_non_nil(delete(empty_slice, 0, 0), "Delete(empty, 0, 0)")
    want_non_nil(delete(([integer]) { 1 }, 0, 1), "Delete([]int{1}, 0, 1)")
    want_nil(delete_func(nil_slice, truth), "DeleteFunc(nil, f)")
    want_non_nil(delete_func(empty_slice, truth), "DeleteFunc(empty, f)")
    want_non_nil(delete_func(([integer]) { 1 }, truth), "DeleteFunc([]int{1}, truth)")
    want_nil(replace(nil_slice, 0, 0), "Replace(nil, 0, 0)")
    want_non_nil(replace(empty_slice, 0, 0), "Replace(empty, 0, 0)")
    want_non_nil(replace(([integer]) { 1 }, 0, 1), "Replace([]int{1}, 0, 1)")
    want_nil(clone(nil_slice), "Clone(nil)")
    want_non_nil(clone(empty_slice), "Clone(empty)")
    want_nil(compact(nil_slice), "Compact(nil)")
    want_non_nil(compact(empty_slice), "Compact(empty)")
    want_nil(compact_func(nil_slice, equal), "CompactFunc(nil)")
    want_non_nil(compact_func(empty_slice, equal), "CompactFunc(empty)")
    want_nil(grow(nil_slice, 0), "Grow(nil, 0)")
    want_non_nil(grow(empty_slice, 0), "Grow(empty, 0)")
    want_nil(clip(nil_slice), "Clip(nil)")
    want_non_nil(clip(empty_slice), "Clip(empty)")
    want_non_nil(clip(([integer]) { 1 }[..<0].clip()), "Clip([]int{1}[:0:0])")
    want_nil(concat(nil_slice, empty_slice, nil_slice, empty_slice), "Concat(nil, ...empty...)")
    want_nil(concat(empty_slice, empty_slice, nil_slice, empty_slice), "Concat(empty, ...empty...)")
    want_nil(concat<[integer]>(), "Concat()")
    want_non_nil(repeat(nil_slice, 0), "Repeat(nil, 0)")
    want_non_nil(repeat(empty_slice, 0), "Repeat(empty, 0)")
    want_non_nil(repeat(nil_slice, 2), "Repeat(nil, 2)")
    want_non_nil(repeat(empty_slice, 2), "Repeat(empty, 2)")
    want_nil(collect(empty_seq), "Collect(empty)")
    want_nil(sorted(empty_seq), "Sorted(empty)")
    want_nil(sorted_func(empty_seq, cmp::compare), "SortedFunc(empty)")
    want_nil(sorted_stable_func(empty_seq, cmp::compare), "SortedStableFunc(empty)")
}
