// Copyright 2023 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/slices/sort_test.go
module slices_test

import cmp
import fmt
import math
import math.rand
import slices as .
import strconv
import strings
import testing

let ints: [integer; 13] = [74, 59, 238, -784, 9845, 959, 905, 0, 0, 42, 7586, -5467984, 7586]

let float64s: [float; 18] = [
    74.3, 59.0, math::inf(1), 238.2, -784.0, 2.3, math::inf(-1), 9845.768, -959.7485, 905, 7.8,
    7.8, 74.3, 59.0, math::inf(1), 238.2, -784.0, 2.3
]

let strs: [string; 8] = ["", "Hello", "foo", "bar", "foo", "f00", "%*&^*&^&", "***"]

export function test_sort_int_slice(mutable t: &testing::T) {
    let data = clone(ints[..])
    sort(data)
    if not is_sorted(data) {
        t.common.errorf("sorted %v", ints)
        t.common.errorf("   got %v", data)
    }
}

export function test_sort_func_int_slice(mutable t: &testing::T) {
    let data = clone(ints[..])
    sort_func(data, function(a: integer, b: integer) -> integer {
        return a - b
    })
    if not is_sorted(data) {
        t.common.errorf("sorted %v", ints)
        t.common.errorf("   got %v", data)
    }
}

export function test_sort_float64_slice(mutable t: &testing::T) {
    let data = clone(float64s[..])
    sort(data)
    if not is_sorted(data) {
        t.common.errorf("sorted %v", float64s)
        t.common.errorf("   got %v", data)
    }
}

export function test_sort_string_slice(mutable t: &testing::T) {
    let data = clone(strs[..])
    sort(data)
    if not is_sorted(data) {
        t.common.errorf("sorted %v", strs)
        t.common.errorf("   got %v", data)
    }
}

export function test_sort_large_random(mutable t: &testing::T) {
    let mutable n = 1000000
    if testing::short() {
        n /= 100
    }
    let mutable data = ([integer])::with_length(n)
    {
        let mutable i = 0
        while i < data.length() {
            data[i] = rand::intn(100)
            i += 1
        }
    }
    if is_sorted(data) {
        t.common.fatalf("terrible rand.rand")
    }
    sort(data)
    if not is_sorted(data) {
        t.common.errorf("sort didn't sort - 1M ints")
    }
}

struct IntPair {
    a: integer,
    b: integer,
}

type IntPairs = [IntPair]

// Pairs compare on a only.
function int_pair_cmp(x: IntPair, y: IntPair) -> integer {
    return x.a - y.a
}

// Record initial order in B.
function (mutable d: IntPairs).init_b() {
    for i in 0..<d.length() {
        d[i].b = i
    }
}

// InOrder checks if a-equal elements were not reordered.
// If reversed is true, expect reverse ordering.
function (d: IntPairs).in_order(reversed: boolean) -> boolean {
    let mutable last_a = -1
    let mutable last_b = 0
    {
        let mutable i = 0
        while i < d.length() {
            if last_a != d[i].a {
                last_a = d[i].a
                last_b = d[i].b
                i += 1
                continue
            }
            if not reversed {
                if d[i].b <= last_b {
                    return false
                }
            } else {
                if d[i].b >= last_b {
                    return false
                }
            }
            last_b = d[i].b
            i += 1
        }
    }
    return true
}

export function test_stability(mutable t: &testing::T) {
    let mutable n = 100000
    let mutable m = 1000
    if testing::short() {
        (n, m) = (1000, 100)
    }
    let mutable data = IntPairs::with_length(n)
    {
        let mutable i = 0
        while i < data.length() {
            data[i].a = rand::intn(m)
            i += 1
        }
    }
    if is_sorted_func(data, int_pair_cmp) {
        t.common.fatalf("terrible rand.rand")
    }
    data.init_b()
    sort_stable_func(data, int_pair_cmp)
    if not is_sorted_func(data, int_pair_cmp) {
        t.common.errorf("Stable didn't sort %d ints", n)
    }
    if not data.in_order(false) {
        t.common.errorf("Stable wasn't stable on %d ints", n)
    }
    data.init_b()
    sort_stable_func(data, int_pair_cmp)
    if not is_sorted_func(data, int_pair_cmp) {
        t.common.errorf("Stable shuffled sorted %d ints (order)", n)
    }
    if not data.in_order(false) {
        t.common.errorf("Stable shuffled sorted %d ints (stability)", n)
    }
    {
        let mutable i = 0
        while i < data.length() {
            data[i].a = data.length() - i
            i += 1
        }
    }
    data.init_b()
    sort_stable_func(data, int_pair_cmp)
    if not is_sorted_func(data, int_pair_cmp) {
        t.common.errorf("Stable didn't sort %d ints", n)
    }
    if not data.in_order(false) {
        t.common.errorf("Stable wasn't stable on %d ints", n)
    }
}

export struct S {
    a: integer,
    b: string,
}

function cmp_s(s1: S, s2: S) -> integer {
    return cmp::compare(s1.a, s2.a)
}

export function test_min_max(mutable t: &testing::T) {
    let int_cmp = function(a: integer, b: integer) -> integer {
        return a - b
    }
    let tests: [struct { data: [integer], want_min: integer, want_max: integer }] = [
        struct { data: [integer], want_min: integer, want_max: integer } { data: [7], want_min: 7, want_max: 7 },
        struct { data: [integer], want_min: integer, want_max: integer } { data: [1, 2], want_min: 1, want_max: 2 },
        struct { data: [integer], want_min: integer, want_max: integer } { data: [2, 1], want_min: 1, want_max: 2 },
        struct { data: [integer], want_min: integer, want_max: integer } { data: [1, 2, 3], want_min: 1, want_max: 3 },
        struct { data: [integer], want_min: integer, want_max: integer } { data: [3, 2, 1], want_min: 1, want_max: 3 },
        struct { data: [integer], want_min: integer, want_max: integer } { data: [2, 1, 3], want_min: 1, want_max: 3 },
        struct { data: [integer], want_min: integer, want_max: integer } { data: [2, 2, 3], want_min: 2, want_max: 3 },
        struct { data: [integer], want_min: integer, want_max: integer } { data: [3, 2, 3], want_min: 2, want_max: 3 },
        struct { data: [integer], want_min: integer, want_max: integer } { data: [0, 2, -9], want_min: -9, want_max: 2 }
    ]
    for tt in tests {
        t.run(fmt::sprintf("%v", tt.data), function(mutable t: &testing::T) {
            let got_min = min(tt.data)
            if got_min != tt.want_min {
                t.common.errorf("Min got %v, want %v", got_min, tt.want_min)
            }
            let got_min_func = min_func(tt.data, int_cmp)
            if got_min_func != tt.want_min {
                t.common.errorf("MinFunc got %v, want %v", got_min_func, tt.want_min)
            }
            let got_max = max(tt.data)
            if got_max != tt.want_max {
                t.common.errorf("Max got %v, want %v", got_max, tt.want_max)
            }
            let got_max_func = max_func(tt.data, int_cmp)
            if got_max_func != tt.want_max {
                t.common.errorf("MaxFunc got %v, want %v", got_max_func, tt.want_max)
            }
        })
    }
    let svals: [S] = [S { a: 1, b: "a" }, S { a: 2, b: "a" }, S { a: 1, b: "b" }, S { a: 2, b: "b" }]
    let got_min = min_func(svals, cmp_s)
    let want_min = S { a: 1, b: "a" }
    if got_min != want_min {
        t.common.errorf("MinFunc(%v) = %v, want %v", svals, got_min, want_min)
    }
    let got_max = max_func(svals, cmp_s)
    let want_max = S { a: 2, b: "a" }
    if got_max != want_max {
        t.common.errorf("MaxFunc(%v) = %v, want %v", svals, got_max, want_max)
    }
}

export function test_min_max_na_ns(mutable t: &testing::T) {
    let fs = [1.0, 999.9, 3.14, -400.4, -5.14]
    if min(fs) != -400.4 {
        t.common.errorf("got min %v, want -400.4", min(fs))
    }
    if max(fs) != 999.9 {
        t.common.errorf("got max %v, want 999.9", max(fs))
    }
    {
        let mutable i = 0
        while i < fs.length() {
            let mutable testfs = clone(fs)
            testfs[i] = math::nan()
            let fmin = min(testfs)
            if not math::is_nan(fmin) {
                t.common.errorf("got min %v, want NaN", fmin)
            }
            let fmax = max(testfs)
            if not math::is_nan(fmax) {
                t.common.errorf("got max %v, want NaN", fmax)
            }
            i += 1
        }
    }
}

export function test_min_max_panics(mutable t: &testing::T) {
    let int_cmp = function(a: integer, b: integer) -> integer {
        return a - b
    }
    let empty_slice = []
    if not panics(function() {
        _ = min(empty_slice)
    }) {
        t.common.errorf("Min([]): got no panic, want panic")
    }
    if not panics(function() {
        _ = max(empty_slice)
    }) {
        t.common.errorf("Max([]): got no panic, want panic")
    }
    if not panics(function() {
        _ = min_func(empty_slice, int_cmp)
    }) {
        t.common.errorf("MinFunc([]): got no panic, want panic")
    }
    if not panics(function() {
        _ = max_func(empty_slice, int_cmp)
    }) {
        t.common.errorf("MaxFunc([]): got no panic, want panic")
    }
}

export function test_binary_search(mutable t: &testing::T) {
    let str1 = ["foo"]
    let str2 = ["ab", "ca"]
    let str3 = ["mo", "qo", "vo"]
    let str4 = ["ab", "ad", "ca", "xy"]
    let str_repeats = ["ba", "ca", "da", "da", "da", "ka", "ma", "ma", "ta"]
    let str_same = ["xx", "xx", "xx"]
    let tests: [struct { data: [string], target: string, want_pos: integer, want_found: boolean }] = [struct { data: [string], target: string, want_pos: integer, want_found: boolean } {
        data: [],
        target: "foo",
        want_pos: 0,
        want_found: false,
    }, struct { data: [string], target: string, want_pos: integer, want_found: boolean } {
        data: [],
        target: "",
        want_pos: 0,
        want_found: false,
    }, struct { data: [string], target: string, want_pos: integer, want_found: boolean } {
        data: str1,
        target: "foo",
        want_pos: 0,
        want_found: true,
    }, struct { data: [string], target: string, want_pos: integer, want_found: boolean } {
        data: str1,
        target: "bar",
        want_pos: 0,
        want_found: false,
    }, struct { data: [string], target: string, want_pos: integer, want_found: boolean } {
        data: str1,
        target: "zx",
        want_pos: 1,
        want_found: false,
    }, struct { data: [string], target: string, want_pos: integer, want_found: boolean } {
        data: str2,
        target: "aa",
        want_pos: 0,
        want_found: false,
    }, struct { data: [string], target: string, want_pos: integer, want_found: boolean } {
        data: str2,
        target: "ab",
        want_pos: 0,
        want_found: true,
    }, struct { data: [string], target: string, want_pos: integer, want_found: boolean } {
        data: str2,
        target: "ad",
        want_pos: 1,
        want_found: false,
    }, struct { data: [string], target: string, want_pos: integer, want_found: boolean } {
        data: str2,
        target: "ca",
        want_pos: 1,
        want_found: true,
    }, struct { data: [string], target: string, want_pos: integer, want_found: boolean } {
        data: str2,
        target: "ra",
        want_pos: 2,
        want_found: false,
    }, struct { data: [string], target: string, want_pos: integer, want_found: boolean } {
        data: str3,
        target: "bb",
        want_pos: 0,
        want_found: false,
    }, struct { data: [string], target: string, want_pos: integer, want_found: boolean } {
        data: str3,
        target: "mo",
        want_pos: 0,
        want_found: true,
    }, struct { data: [string], target: string, want_pos: integer, want_found: boolean } {
        data: str3,
        target: "nb",
        want_pos: 1,
        want_found: false,
    }, struct { data: [string], target: string, want_pos: integer, want_found: boolean } {
        data: str3,
        target: "qo",
        want_pos: 1,
        want_found: true,
    }, struct { data: [string], target: string, want_pos: integer, want_found: boolean } {
        data: str3,
        target: "tr",
        want_pos: 2,
        want_found: false,
    }, struct { data: [string], target: string, want_pos: integer, want_found: boolean } {
        data: str3,
        target: "vo",
        want_pos: 2,
        want_found: true,
    }, struct { data: [string], target: string, want_pos: integer, want_found: boolean } {
        data: str3,
        target: "xr",
        want_pos: 3,
        want_found: false,
    }, struct { data: [string], target: string, want_pos: integer, want_found: boolean } {
        data: str4,
        target: "aa",
        want_pos: 0,
        want_found: false,
    }, struct { data: [string], target: string, want_pos: integer, want_found: boolean } {
        data: str4,
        target: "ab",
        want_pos: 0,
        want_found: true,
    }, struct { data: [string], target: string, want_pos: integer, want_found: boolean } {
        data: str4,
        target: "ac",
        want_pos: 1,
        want_found: false,
    }, struct { data: [string], target: string, want_pos: integer, want_found: boolean } {
        data: str4,
        target: "ad",
        want_pos: 1,
        want_found: true,
    }, struct { data: [string], target: string, want_pos: integer, want_found: boolean } {
        data: str4,
        target: "ax",
        want_pos: 2,
        want_found: false,
    }, struct { data: [string], target: string, want_pos: integer, want_found: boolean } {
        data: str4,
        target: "ca",
        want_pos: 2,
        want_found: true,
    }, struct { data: [string], target: string, want_pos: integer, want_found: boolean } {
        data: str4,
        target: "cc",
        want_pos: 3,
        want_found: false,
    }, struct { data: [string], target: string, want_pos: integer, want_found: boolean } {
        data: str4,
        target: "dd",
        want_pos: 3,
        want_found: false,
    }, struct { data: [string], target: string, want_pos: integer, want_found: boolean } {
        data: str4,
        target: "xy",
        want_pos: 3,
        want_found: true,
    }, struct { data: [string], target: string, want_pos: integer, want_found: boolean } {
        data: str4,
        target: "zz",
        want_pos: 4,
        want_found: false,
    }, struct { data: [string], target: string, want_pos: integer, want_found: boolean } {
        data: str_repeats,
        target: "da",
        want_pos: 2,
        want_found: true,
    }, struct { data: [string], target: string, want_pos: integer, want_found: boolean } {
        data: str_repeats,
        target: "db",
        want_pos: 5,
        want_found: false,
    }, struct { data: [string], target: string, want_pos: integer, want_found: boolean } {
        data: str_repeats,
        target: "ma",
        want_pos: 6,
        want_found: true,
    }, struct { data: [string], target: string, want_pos: integer, want_found: boolean } {
        data: str_repeats,
        target: "mb",
        want_pos: 8,
        want_found: false,
    }, struct { data: [string], target: string, want_pos: integer, want_found: boolean } {
        data: str_same,
        target: "xx",
        want_pos: 0,
        want_found: true,
    }, struct { data: [string], target: string, want_pos: integer, want_found: boolean } {
        data: str_same,
        target: "ab",
        want_pos: 0,
        want_found: false,
    }, struct { data: [string], target: string, want_pos: integer, want_found: boolean } {
        data: str_same,
        target: "zz",
        want_pos: 3,
        want_found: false,
    }]
    for tt in tests {
        t.run(tt.target, function(mutable t: &testing::T) {
            {
                let (pos, found) = binary_search(tt.data, tt.target)
                if pos != tt.want_pos or found != tt.want_found {
                    t.common.errorf("BinarySearch got (%v, %v), want (%v, %v)", pos, found, tt.want_pos, tt.want_found)
                }
            }
            {
                let (pos, found) = binary_search_func(tt.data, tt.target, strings::compare)
                if pos != tt.want_pos or found != tt.want_found {
                    t.common.errorf("BinarySearchFunc got (%v, %v), want (%v, %v)", pos, found, tt.want_pos, tt.want_found)
                }
            }
        })
    }
}

export function test_binary_search_ints(mutable t: &testing::T) {
    let data = [20, 30, 40, 50, 60, 70, 80, 90]
    let tests: [struct { target: integer, want_pos: integer, want_found: boolean }] = [struct { target: integer, want_pos: integer, want_found: boolean } { target: 20, want_pos: 0, want_found: true }, struct { target: integer, want_pos: integer, want_found: boolean } { target: 23, want_pos: 1, want_found: false }, struct { target: integer, want_pos: integer, want_found: boolean } { target: 43, want_pos: 3, want_found: false }, struct { target: integer, want_pos: integer, want_found: boolean } { target: 80, want_pos: 6, want_found: true }]
    for tt in tests {
        t.run(strconv::itoa(tt.target), function(mutable t: &testing::T) {
            {
                let (pos, found) = binary_search(data, tt.target)
                if pos != tt.want_pos or found != tt.want_found {
                    t.common.errorf("BinarySearch got (%v, %v), want (%v, %v)", pos, found, tt.want_pos, tt.want_found)
                }
            }
            {
                let cmp = function(a: integer, b: integer) -> integer {
                    return a - b
                }
                let (pos, found) = binary_search_func(data, tt.target, cmp)
                if pos != tt.want_pos or found != tt.want_found {
                    t.common.errorf("BinarySearchFunc got (%v, %v), want (%v, %v)", pos, found, tt.want_pos, tt.want_found)
                }
            }
        })
    }
}

export function test_binary_search_floats(mutable t: &testing::T) {
    let data = [math::nan(), -0.25, 0.0, 1.4]
    let tests: [struct { target: float, want_pos: integer, want_found: boolean }] = [
        struct { target: float, want_pos: integer, want_found: boolean } { target: math::nan(), want_pos: 0, want_found: true },
        struct { target: float, want_pos: integer, want_found: boolean } { target: math::inf(-1), want_pos: 1, want_found: false },
        struct { target: float, want_pos: integer, want_found: boolean } { target: -0.25, want_pos: 1, want_found: true },
        struct { target: float, want_pos: integer, want_found: boolean } { target: 0.0, want_pos: 2, want_found: true },
        struct { target: float, want_pos: integer, want_found: boolean } { target: 1.4, want_pos: 3, want_found: true },
        struct { target: float, want_pos: integer, want_found: boolean } { target: 1.5, want_pos: 4, want_found: false }
    ]
    for tt in tests {
        t.run(fmt::sprintf("%v", tt.target), function(mutable t: &testing::T) {
            {
                let (pos, found) = binary_search(data, tt.target)
                if pos != tt.want_pos or found != tt.want_found {
                    t.common.errorf("BinarySearch got (%v, %v), want (%v, %v)", pos, found, tt.want_pos, tt.want_found)
                }
            }
        })
    }
}

export function test_binary_search_func(mutable t: &testing::T) {
    let data = [1, 10, 11, 2]
    let cmp = function(a: integer, b: string) -> integer {
        return strings::compare(strconv::itoa(a), b)
    }
    let (pos, found) = binary_search_func(data, "2", cmp)
    if pos != 3 or not found {
        t.common.errorf("BinarySearchFunc(%v, %q, cmp) = %v, %v, want %v, %v", data, "2", pos, found, 3, true)
    }
}
