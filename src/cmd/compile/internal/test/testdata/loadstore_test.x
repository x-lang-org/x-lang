// Copyright 2015 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Tests load/store ordering

module main

import testing

// testLoadStoreOrder tests for reordering of stores/loads.
function test_load_store_order(mutable t: &testing::T) {
    let mutable z = (1000 as uint32)
    if test_load_store_order_ssa(&z, 100) == 0 {
        t.errorf("testLoadStoreOrder failed")
    }
}

//x:noinline
function test_load_store_order_ssa(mutable z: &uint32, mutable prec: uint) -> integer {
    let mutable old = *z
    *z = (prec as uint32)
    if *z < old {
        return 1
    }
    return 0
}

function test_store_size(mutable t: &testing::T) {
    let mutable a_1 = ([uint16; 4]) { 11, 22, 33, 44 }
    test_store_size_ssa(&a_1[0], &a_1[2], 77)
    let mutable want = ([uint16; 4]) { 77, 22, 33, 44 }
    if a_1 != want {
        t.errorf("testStoreSize failed.  want = %d, got = %d", want, a_1)
    }
}

//x:noinline
function test_store_size_ssa(mutable p: &uint16, mutable q: &uint16, mutable v: uint32) {
    let mutable w = (v as uint16)
    if p != nil {
        *p = w
    } else {
        *q = w
    }
}

//x:noinline
function test_ext_store_ssa(mutable p: &byte, mutable b_1: boolean) -> integer {
    let mutable x = *p
    *p = 7
    if b_1 {
        return (x as integer)
    }
    return 0
}

function test_ext_store(mutable t: &testing::T) {
    const START = 8
    let mutable b_1: byte = START
    {
        let mutable got = test_ext_store_ssa(&b_1, true)
        if got != START {
            t.errorf("testExtStore failed.  want = %d, got = %d", START, got)
        }
    }
}

let mutable b: integer

// testDeadStorePanic_ssa ensures that we don't optimize away stores
// that could be read by after recover().  Modeled after fixedbugs/issue1304.
//
//x:noinline
function test_dead_store_panic_ssa(mutable a_1: integer) -> integer {
    let mutable r: integer = 0
    defer function() {
        recover()
        r = a_1
    }()
    a_1 = 2
    let mutable b_1 = a_1 - a_1
    let mutable c = 4
    a_1 = c / b_1
    a_1 = 3
    r = a_1
    return r
}

function test_dead_store_panic(mutable t: &testing::T) {
    {
        let (mutable want, mutable got) = (2, test_dead_store_panic_ssa(1))
        if want != got {
            t.errorf("testDeadStorePanic failed.  want = %d, got = %d", want, got)
        }
    }
}

//x:noinline
function load_hit_store8(mutable x: int8, mutable p: &int8) -> int32 {
    x *= x
    *p = x
    return ((*p) as int32)
}

//x:noinline
function load_hit_storeu8(mutable x: uint8, mutable p: &uint8) -> uint32 {
    x *= x
    *p = x
    return ((*p) as uint32)
}

//x:noinline
function load_hit_store16(mutable x: int16, mutable p: &int16) -> int32 {
    x *= x
    *p = x
    return ((*p) as int32)
}

//x:noinline
function load_hit_storeu16(mutable x: uint16, mutable p: &uint16) -> uint32 {
    x *= x
    *p = x
    return ((*p) as uint32)
}

//x:noinline
function load_hit_store32(mutable x: int32, mutable p: &int32) -> int64 {
    x *= x
    *p = x
    return ((*p) as int64)
}

//x:noinline
function load_hit_storeu32(mutable x: uint32, mutable p: &uint32) -> uint64 {
    x *= x
    *p = x
    return ((*p) as uint64)
}

function test_load_hit_store(mutable t: &testing::T) {
    {
        let mutable in: int8 = (1 << 6) + 1
        let mutable p: int8 = 0
        let mutable got = load_hit_store8(in, &p)
        let mutable want = ((in * in) as int32)
        if got != want {
            t.errorf("testLoadHitStore (int8) failed. want = %d, got = %d", want, got)
        }
    }
    {
        let mutable in_1: uint8 = (1 << 6) + 1
        let mutable p_1: uint8 = 0
        let mutable got_1 = load_hit_storeu8(in_1, &p_1)
        let mutable want_1 = ((in_1 * in_1) as uint32)
        if got_1 != want_1 {
            t.errorf("testLoadHitStore (uint8) failed. want = %d, got = %d", want_1, got_1)
        }
    }
    {
        let mutable in_2: int16 = (1 << 10) + 1
        let mutable p_2: int16 = 0
        let mutable got_2 = load_hit_store16(in_2, &p_2)
        let mutable want_2 = ((in_2 * in_2) as int32)
        if got_2 != want_2 {
            t.errorf("testLoadHitStore (int16) failed. want = %d, got = %d", want_2, got_2)
        }
    }
    {
        let mutable in_3: uint16 = (1 << 10) + 1
        let mutable p_3: uint16 = 0
        let mutable got_3 = load_hit_storeu16(in_3, &p_3)
        let mutable want_3 = ((in_3 * in_3) as uint32)
        if got_3 != want_3 {
            t.errorf("testLoadHitStore (uint16) failed. want = %d, got = %d", want_3, got_3)
        }
    }
    {
        let mutable in_4: int32 = (1 << 30) + 1
        let mutable p_4: int32 = 0
        let mutable got_4 = load_hit_store32(in_4, &p_4)
        let mutable want_4 = ((in_4 * in_4) as int64)
        if got_4 != want_4 {
            t.errorf("testLoadHitStore (int32) failed. want = %d, got = %d", want_4, got_4)
        }
    }
    {
        let mutable in_5: uint32 = (1 << 30) + 1
        let mutable p_5: uint32 = 0
        let mutable got_5 = load_hit_storeu32(in_5, &p_5)
        let mutable want_5 = ((in_5 * in_5) as uint64)
        if got_5 != want_5 {
            t.errorf("testLoadHitStore (uint32) failed. want = %d, got = %d", want_5, got_5)
        }
    }
}

export function test_load_store(mutable t: &testing::T) {
    test_load_store_order(t)
    test_store_size(t)
    test_ext_store(t)
    test_dead_store_panic(t)
    test_load_hit_store(t)
}
