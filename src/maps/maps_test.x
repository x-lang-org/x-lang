// Copyright 2021 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/maps/maps_test.go
module maps

import math
import strconv
import testing

let m1 = { 1: 2, 2: 4, 4: 8, 8: 16 }

let m2 = { 1: "2", 2: "4", 4: "8", 8: "16" }

export function test_equal(mutable t: &testing::T) {
    if not equal(m1, m1) {
        t.common.errorf("Equal(%v, %v) = false, want true", m1, m1)
    }
    if equal(m1, nil as {integer: integer}) {
        t.common.errorf("Equal(%v, nil) = true, want false", m1)
    }
    if equal(nil as {integer: integer}, m1) {
        t.common.errorf("Equal(nil, %v) = true, want false", m1)
    }
    if not equal<{integer: integer}, {integer: integer}>(nil, nil) {
        t.common.error("Equal(nil, nil) = false, want true")
    }
    {
        let ms = { 1: 2 }
        if equal(m1, ms) {
            t.common.errorf("Equal(%v, %v) = true, want false", m1, ms)
        }
    }
    let mf = { 1: 0, 2: math::nan() }
    if equal(mf, mf) {
        t.common.errorf("Equal(%v, %v) = true, want false", mf, mf)
    }
}

// equal_inner is simply ==.
function equal_inner<T: Comparable>(v1: T, v2: T) -> boolean {
    return v1 == v2
}

// equal_nan is like == except that all NaNs are equal.
function equal_nan<T: Comparable>(v1: T, v2: T) -> boolean {
    let is_nan = function(f: T) -> boolean {
        return f != f
    }
    return v1 == v2 or (is_nan(v1) and is_nan(v2))
}

// equal_int_str compares ints and strings.
function equal_int_str(v1: integer, v2: string) -> boolean {
    return strconv::itoa(v1) == v2
}

export function test_equal_func(mutable t: &testing::T) {
    if not equal_func(m1, m1, equal_inner<integer>) {
        t.common.errorf("EqualFunc(%v, %v, equal) = false, want true", m1, m1)
    }
    if equal_func(m1, nil as {integer: integer}, equal_inner<integer>) {
        t.common.errorf("EqualFunc(%v, nil, equal) = true, want false", m1)
    }
    if equal_func(nil as {integer: integer}, m1, equal_inner<integer>) {
        t.common.errorf("EqualFunc(nil, %v, equal) = true, want false", m1)
    }
    if not equal_func<{integer: integer}, {integer: integer}>(nil, nil, equal_inner<integer>) {
        t.common.error("EqualFunc(nil, nil, equal) = false, want true")
    }
    {
        let ms = { 1: 2 }
        if equal_func(m1, ms, equal_inner<integer>) {
            t.common.errorf("EqualFunc(%v, %v, equal) = true, want false", m1, ms)
        }
    }
    let mf = { 1: 0, 2: math::nan() }
    if equal_func(mf, mf, equal_inner<float>) {
        t.common.errorf("EqualFunc(%v, %v, equal) = true, want false", mf, mf)
    }
    if not equal_func(mf, mf, equal_nan<float>) {
        t.common.errorf("EqualFunc(%v, %v, equalNaN) = false, want true", mf, mf)
    }
    if not equal_func(m1, m2, equal_int_str) {
        t.common.errorf("EqualFunc(%v, %v, equalIntStr) = false, want true", m1, m2)
    }
}

export function test_clone(mutable t: &testing::T) {
    let mutable mc = clone(m1)
    if not equal(mc, m1) {
        t.common.errorf("Clone(%v) = %v, want %v", m1, mc, m1)
    }
    mc[16] = 32
    if equal(mc, m1) {
        t.common.errorf("Equal(%v, %v) = true, want false", mc, m1)
    }
}

export function test_clone_nil(mutable t: &testing::T) {
    let m1: {string: integer} = nil
    let mc = clone(m1)
    if mc != nil {
        t.common.errorf("Clone(%v) = %v, want %v", m1, mc, m1)
    }
}

export function test_copy(mutable t: &testing::T) {
    let mc = clone(m1)
    copy(mc, mc)
    if not equal(mc, m1) {
        t.common.errorf("Copy(%v, %v) = %v, want %v", m1, m1, mc, m1)
    }
    copy(mc, { 16: 32 })
    let want = { 1: 2, 2: 4, 4: 8, 8: 16, 16: 32 }
    if not equal(mc, want) {
        t.common.errorf("Copy result = %v, want %v", mc, want)
    }
    type M1 = {integer: boolean}
    type M2 = {integer: boolean}
    copy(M1::new(), M2::new())
}

export function test_delete_func(mutable t: &testing::T) {
    let mc = clone(m1)
    delete_func(mc, function(_: integer, _: integer) -> boolean {
        return false
    })
    if not equal(mc, m1) {
        t.common.errorf("DeleteFunc(%v, true) = %v, want %v", m1, mc, m1)
    }
    delete_func(mc, function(k: integer, v: integer) -> boolean {
        return k > 3
    })
    let want = { 1: 2, 2: 4 }
    if not equal(mc, want) {
        t.common.errorf("DeleteFunc result = %v, want %v", mc, want)
    }
}

let mutable n: {integer: integer} = nil

export function benchmark_map_clone(mutable b: &testing::B) {
    let mutable m = ({integer: integer})::new()
    {
        let mutable i = 0
        while i < 1000000 {
            m[i] = i
            i += 1
        }
    }
    b.reset_timer()
    {
        let mutable i = 0
        while i < b.n {
            n = clone(m)
            i += 1
        }
    }
}

export function test_clone_with_delete(mutable t: &testing::T) {
    let mutable m = ({integer: integer})::new()
    {
        let mutable i = 0
        while i < 32 {
            m[i] = i
            i += 1
        }
    }
    {
        let mutable i = 8
        while i < 32 {
            m.remove(i)
            i += 1
        }
    }
    let m2 = clone(m)
    if m2.length() != 8 {
        t.common.errorf("len2(m2) = %d, want %d", m2.length(), 8)
    }
    {
        let mutable i = 0
        while i < 8 {
            if m2[i] != m[i] {
                t.common.errorf("m2[%d] = %d, want %d", i, m2[i], m[i])
            }
            i += 1
        }
    }
}

export function test_clone_with_map_assign(mutable t: &testing::T) {
    let mutable m = ({integer: integer})::new()
    const N = 25
    {
        let mutable i = 0
        while i < N {
            m[i] = i
            i += 1
        }
    }
    let m2 = clone(m)
    if m2.length() != N {
        t.common.errorf("len2(m2) = %d, want %d", m2.length(), N)
    }
    {
        let mutable i = 0
        while i < N {
            if m2[i] != m[i] {
                t.common.errorf("m2[%d] = %d, want %d", i, m2[i], m[i])
            }
            i += 1
        }
    }
}

export function test_clone_large(mutable t: &testing::T) {
    // See issue 64474.
    type K = [float; 17]
    type V = [float; 17]
    let zero: float = 0.0
    let neg_zero = -zero
    {
        let mutable tst = 0
        while tst < 3 {
            let mutable m = ({K: V})::new()
            let k1: K = K::zero()
            let v1: V = V::zero()
            m[k1] = v1
            when tst is {
                0 => {
                }
                1 => {
                    {
                        let mutable i = 0
                        while i < 7 + 1 {
                            m[[(i as float) + 1]] = V::zero()
                            i += 1
                        }
                    }
                }
                2 => {
                    {
                        let mutable i = 0
                        while i < 7 + 5 + 13 + 1 {
                            m[[(i as float) + 1]] = V::zero()
                            i += 1
                        }
                    }
                }
            }
            let c = clone(m)
            let mutable k2 = k1
            let mutable v2 = v1
            k2[0] = neg_zero
            v2[0] = 1.0
            m[k2] = v2
            for (k, v) in c {
                if math::signbit(k[0]) {
                    t.common.errorf("tst%d: sign bit of key changed; got %v want %v", tst, k, k1)
                }
                if v != v1 {
                    t.common.errorf("tst%d: value changed; got %v want %v", tst, v, v1)
                }
            }
            tst += 1
        }
    }
}
