// Copyright 2015 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// string_ssa.go tests string operations.

module main

import testing

//x:noinline
function test_string_slice1_ssa(mutable a_1: string, mutable i: integer, mutable j: integer) -> string {
    return a_1[i..]
}

//x:noinline
function test_string_slice2_ssa(mutable a_1: string, mutable i: integer, mutable j: integer) -> string {
    return a_1[..<j]
}

//x:noinline
function test_string_slice12_ssa(mutable a_1: string, mutable i: integer, mutable j: integer) -> string {
    return a_1[i..<j]
}

function test_string_slice(mutable t: &testing::T) {
    let mutable tests_1 = ([struct { fn: (string, integer, integer) -> string, s: string, low: integer, high: integer, want: string }; 12]) { struct { fn: (string, integer, integer) -> string, s: string, low: integer, high: integer, want: string } { fn: test_string_slice1_ssa, s: "foobar", low: 0, high: -1, want: "foobar" }, struct { fn: (string, integer, integer) -> string, s: string, low: integer, high: integer, want: string } { fn: test_string_slice1_ssa, s: "foobar", low: 3, high: -1, want: "bar" }, struct { fn: (string, integer, integer) -> string, s: string, low: integer, high: integer, want: string } { fn: test_string_slice1_ssa, s: "foobar", low: 6, high: -1, want: "" }, struct { fn: (string, integer, integer) -> string, s: string, low: integer, high: integer, want: string } { fn: test_string_slice2_ssa, s: "foobar", low: -1, high: 0, want: "" }, struct { fn: (string, integer, integer) -> string, s: string, low: integer, high: integer, want: string } { fn: test_string_slice2_ssa, s: "foobar", low: -1, high: 3, want: "foo" }, struct { fn: (string, integer, integer) -> string, s: string, low: integer, high: integer, want: string } { fn: test_string_slice2_ssa, s: "foobar", low: -1, high: 6, want: "foobar" }, struct { fn: (string, integer, integer) -> string, s: string, low: integer, high: integer, want: string } { fn: test_string_slice12_ssa, s: "foobar", low: 0, high: 6, want: "foobar" }, struct { fn: (string, integer, integer) -> string, s: string, low: integer, high: integer, want: string } { fn: test_string_slice12_ssa, s: "foobar", low: 0, high: 0, want: "" }, struct { fn: (string, integer, integer) -> string, s: string, low: integer, high: integer, want: string } { fn: test_string_slice12_ssa, s: "foobar", low: 6, high: 6, want: "" }, struct { fn: (string, integer, integer) -> string, s: string, low: integer, high: integer, want: string } { fn: test_string_slice12_ssa, s: "foobar", low: 1, high: 5, want: "ooba" }, struct { fn: (string, integer, integer) -> string, s: string, low: integer, high: integer, want: string } { fn: test_string_slice12_ssa, s: "foobar", low: 3, high: 3, want: "" }, struct { fn: (string, integer, integer) -> string, s: string, low: integer, high: integer, want: string } { fn: test_string_slice12_ssa, s: "", low: 0, high: 0, want: "" } }
    for (i, test_1) in tests_1 {
        {
            let mutable got = test_1.fn(test_1.s, test_1.low, test_1.high)
            if test_1.want != got {
                t.errorf("#%d %s[%d,%d] = %s, want %s", i, test_1.s, test_1.low, test_1.high, got, test_1.want)
            }
        }
    }
}

struct Prefix {
    prefix: string,
}

function (mutable p: &Prefix).slice_ssa() {
    p.prefix = p.prefix[..<3]
}

//x:noinline
function test_struct_slice(mutable t: &testing::T) {
    let mutable p = &Prefix { prefix: "prefix" }
    p.slice_ssa()
    if "pre" != p.prefix {
        t.errorf("wrong field slice: wanted %s got %s", "pre", p.prefix)
    }
}

function test_string_slice_panic(mutable t: &testing::T) {
    defer function() {
        {
            let mutable r = recover()
            if r != nil {
            }
        }
    }()
    let mutable str = "foobar"
    t.errorf("got %s and expected to panic, but didn't", test_string_slice12_ssa(str, 3, 9))
}

const ACCURACY_NAME = "BelowExactAbove"

let accuracy_index = ([uint8; 4]) { 0, 5, 10, 15 }

//x:noinline
function test_small_index_type_ssa(mutable i: integer) -> string {
    return ACCURACY_NAME[accuracy_index[i]..<accuracy_index[i + 1]]
}

function test_small_index_type(mutable t: &testing::T) {
    let mutable tests_1 = ([struct { i: integer, want: string }]) { struct { i: integer, want: string } { i: 0, want: "Below" }, struct { i: integer, want: string } { i: 1, want: "Exact" }, struct { i: integer, want: string } { i: 2, want: "Above" } }
    for (i, test_1) in tests_1 {
        {
            let mutable got = test_small_index_type_ssa(test_1.i)
            if got != test_1.want {
                t.errorf("#%d got %s wanted %s", i, got, test_1.want)
            }
        }
    }
}

//x:noinline
function test_int64_index_ssa(mutable s_1: string, mutable i: int64) -> byte {
    return s_1[i]
}

//x:noinline
function test_int64_slice_ssa(mutable s_1: string, mutable i: int64, mutable j: int64) -> string {
    return s_1[i..<j]
}

function test_int64_index(mutable t: &testing::T) {
    let mutable tests_1 = ([struct { i: int64, j: int64, b: byte, s: string }]) { struct { i: int64, j: int64, b: byte, s: string } { i: 0, j: 5, b: 'B', s: "Below" }, struct { i: int64, j: int64, b: byte, s: string } { i: 5, j: 10, b: 'E', s: "Exact" }, struct { i: int64, j: int64, b: byte, s: string } { i: 10, j: 15, b: 'A', s: "Above" } }
    let mutable str = "BelowExactAbove"
    for (i, test_1) in tests_1 {
        {
            let mutable got = test_int64_index_ssa(str, test_1.i)
            if got != test_1.b {
                t.errorf("#%d got %d wanted %d", i, got, test_1.b)
            }
        }
        {
            let mutable got_1 = test_int64_slice_ssa(str, test_1.i, test_1.j)
            if got_1 != test_1.s {
                t.errorf("#%d got %s wanted %s", i, got_1, test_1.s)
            }
        }
    }
}

function test_int64_index_panic(mutable t: &testing::T) {
    defer function() {
        {
            let mutable r = recover()
            if r != nil {
            }
        }
    }()
    let mutable str = "foobar"
    t.errorf("got %d and expected to panic, but didn't", test_int64_index_ssa(str, (1 << 32) + 1))
}

function test_int64_slice_panic(mutable t: &testing::T) {
    defer function() {
        {
            let mutable r = recover()
            if r != nil {
            }
        }
    }()
    let mutable str = "foobar"
    t.errorf("got %s and expected to panic, but didn't", test_int64_slice_ssa(str, 1 << 32, (1 << 32) + 1))
}

//x:noinline
function test_string_elem_ssa(mutable s_1: string, mutable i: integer) -> byte {
    return s_1[i]
}

function test_string_elem(mutable t: &testing::T) {
    let mutable tests_1 = ([struct { s: string, i: integer, n: byte }]) { struct { s: string, i: integer, n: byte } { s: "foobar", i: 3, n: 98 }, struct { s: string, i: integer, n: byte } { s: "foobar", i: 0, n: 102 }, struct { s: string, i: integer, n: byte } { s: "foobar", i: 5, n: 114 } }
    for test_1 in tests_1 {
        {
            let mutable got = test_string_elem_ssa(test_1.s, test_1.i)
            if got != test_1.n {
                t.errorf("testStringElem \"%s\"[%d] = %d, wanted %d", test_1.s, test_1.i, got, test_1.n)
            }
        }
    }
}

//x:noinline
function test_string_elem_const_ssa(mutable i: integer) -> byte {
    let mutable s_1 = "foobar"
    return s_1[i]
}

function test_string_elem_const(mutable t: &testing::T) {
    {
        let mutable got = test_string_elem_const_ssa(3)
        if got != 98 {
            t.errorf("testStringElemConst= %d, wanted 98", got)
        }
    }
}

export function test_string(mutable t: &testing::T) {
    test_string_slice(t)
    test_string_slice_panic(t)
    test_struct_slice(t)
    test_small_index_type(t)
    test_string_elem(t)
    test_string_elem_const(t)
    test_int64_index(t)
    test_int64_index_panic(t)
    test_int64_slice_panic(t)
}
