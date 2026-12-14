// run
// Copyright 2021 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.1 — test/typeparam/maps.x
module main

import fmt
import math
import sort

// _Equal reports whether two slices are equal: the same length and all
// elements equal. All floating point NaNs are considered equal.
function slice_equal<Elem: Comparable>(s1: [Elem], s2: [Elem]) -> boolean {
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

// keys returns the keys of the map m.
// The keys will be an indeterminate order.
function keys<K: Comparable, V>(m: {K: V}) -> [K] {
    let mutable r = ([K])::with_capacity(m.length())
    for k in m.keys() {
        r = r.appending(k)
    }
    return r
}

// values returns the values of the map m.
// The values will be in an indeterminate order.
function values<K: Comparable, V>(m: {K: V}) -> [V] {
    let mutable r = ([V])::with_capacity(m.length())
    for v in m.values() {
        r = r.appending(v)
    }
    return r
}

// equal reports whether two maps contain the same key/value pairs.
// _Values are compared using ==.
function equal<K: Comparable, V: Comparable>(m1: {K: V}, m2: {K: V}) -> boolean {
    if m1.length() != m2.length() {
        return false
    }
    for (k, v1) in m1 {
        {
            let (v2, ok) = m2[k]
            if not ok or v1 != v2 {
                return false
            }
        }
    }
    return true
}

// copy returns a copy of m.
function copy<K: Comparable, V>(m: {K: V}) -> {K: V} {
    let mutable r = ({K: V})::with_capacity(m.length())
    for (k, v) in m {
        r[k] = v
    }
    return r
}

// add adds all key/value pairs in m2 to m1. _Keys in m2 that are already
// present in m1 will be overwritten with the value in m2.
function add<K: Comparable, V>(mutable m1: {K: V}, m2: {K: V}) {
    for (k, v) in m2 {
        m1[k] = v
    }
}

// sub removes all keys in m2 from m1. _Keys in m2 that are not present
// in m1 are ignored. The values in m2 are ignored.
function sub<K: Comparable, V>(m1: {K: V}, m2: {K: V}) {
    for k in m2.keys() {
        m1.remove(k)
    }
}

// intersect removes all keys from m1 that are not present in m2.
// _Keys in m2 that are not in m1 are ignored. The values in m2 are ignored.
function intersect<K: Comparable, V>(m1: {K: V}, m2: {K: V}) {
    for k in m1.keys() {
        {
            let (_, ok) = m2[k]
            if not ok {
                m1.remove(k)
            }
        }
    }
}

// filter deletes any key/value pairs from m for which f returns false.
function filter<K: Comparable, V>(m: {K: V}, f: (K, V) -> boolean) {
    for (k, v) in m {
        if not f(k, v) {
            m.remove(k)
        }
    }
}

// transform_values applies f to each value in m. The keys remain unchanged.
function transform_values<K: Comparable, V>(mutable m: {K: V}, f: (V) -> V) {
    for (k, v) in m {
        m[k] = f(v)
    }
}

let m1 = { 1: 2, 2: 4, 4: 8, 8: 16 }

let m2 = { 1: "2", 2: "4", 4: "8", 8: "16" }

export function test_keys() {
    let want = [1, 2, 4, 8]
    let got1 = keys(m1)
    sort::ints(got1)
    if not slice_equal(got1, want) {
        panic(fmt::sprintf("_Keys(%v) = %v, want %v", m1, got1, want))
    }
    let got2 = keys(m2)
    sort::ints(got2)
    if not slice_equal(got2, want) {
        panic(fmt::sprintf("_Keys(%v) = %v, want %v", m2, got2, want))
    }
}

export function test_values() {
    let got1 = values(m1)
    let want1 = [2, 4, 8, 16]
    sort::ints(got1)
    if not slice_equal(got1, want1) {
        panic(fmt::sprintf("_Values(%v) = %v, want %v", m1, got1, want1))
    }
    let got2 = values(m2)
    let want2 = ["16", "2", "4", "8"]
    sort::strings(got2)
    if not slice_equal(got2, want2) {
        panic(fmt::sprintf("_Values(%v) = %v, want %v", m2, got2, want2))
    }
}

export function test_equal() {
    if not equal(m1, m1) {
        panic(fmt::sprintf("_Equal(%v, %v) = false, want true", m1, m1))
    }
    if equal(m1, nil) {
        panic(fmt::sprintf("_Equal(%v, nil) = true, want false", m1))
    }
    if equal(nil, m1) {
        panic(fmt::sprintf("_Equal(nil, %v) = true, want false", m1))
    }
    if not equal<integer, integer>(nil, nil) {
        panic("_Equal(nil, nil) = false, want true")
    }
    {
        let ms = { 1: 2 }
        if equal(m1, ms) {
            panic(fmt::sprintf("_Equal(%v, %v) = true, want false", m1, ms))
        }
    }
    let mf = { 1: 0, 2: math::nan() }
    if equal(mf, mf) {
        panic(fmt::sprintf("_Equal(%v, %v) = true, want false", mf, mf))
    }
}

export function test_copy() {
    let mutable m2 = copy(m1)
    if not equal(m1, m2) {
        panic(fmt::sprintf("_Copy(%v) = %v, want %v", m1, m2, m1))
    }
    m2[16] = 32
    if equal(m1, m2) {
        panic(fmt::sprintf("_Equal(%v, %v) = true, want false", m1, m2))
    }
}

export function test_add() {
    let mc = copy(m1)
    add(mc, mc)
    if not equal(mc, m1) {
        panic(fmt::sprintf("_Add(%v, %v) = %v, want %v", m1, m1, mc, m1))
    }
    add(mc, { 16: 32 })
    let want = { 1: 2, 2: 4, 4: 8, 8: 16, 16: 32 }
    if not equal(mc, want) {
        panic(fmt::sprintf("_Add result = %v, want %v", mc, want))
    }
}

export function test_sub() {
    let mutable mc = copy(m1)
    sub(mc, mc)
    if mc.length() > 0 {
        panic(fmt::sprintf("_Sub(%v, %v) = %v, want empty map", m1, m1, mc))
    }
    mc = copy(m1)
    sub(mc, { 1: 0 })
    let want = { 2: 4, 4: 8, 8: 16 }
    if not equal(mc, want) {
        panic(fmt::sprintf("_Sub result = %v, want %v", mc, want))
    }
}

export function test_intersect() {
    let mc = copy(m1)
    intersect(mc, mc)
    if not equal(mc, m1) {
        panic(fmt::sprintf("_Intersect(%v, %v) = %v, want %v", m1, m1, mc, m1))
    }
    intersect(mc, { 1: 0, 2: 0 })
    let want = { 1: 2, 2: 4 }
    if not equal(mc, want) {
        panic(fmt::sprintf("_Intersect result = %v, want %v", mc, want))
    }
}

export function test_filter() {
    let mc = copy(m1)
    filter(mc, function(_: integer, _: integer) -> boolean {
        return true
    })
    if not equal(mc, m1) {
        panic(fmt::sprintf("_Filter(%v, true) = %v, want %v", m1, mc, m1))
    }
    filter(mc, function(k: integer, v: integer) -> boolean {
        return k < 3
    })
    let want = { 1: 2, 2: 4 }
    if not equal(mc, want) {
        panic(fmt::sprintf("_Filter result = %v, want %v", mc, want))
    }
}

export function test_transform_values() {
    let mc = copy(m1)
    transform_values(mc, function(i: integer) -> integer {
        return i / 2
    })
    let want = { 1: 1, 2: 2, 4: 4, 8: 8 }
    if not equal(mc, want) {
        panic(fmt::sprintf("_TransformValues result = %v, want %v", mc, want))
    }
}

function main() {
    test_keys()
    test_values()
    test_equal()
    test_copy()
    test_add()
    test_sub()
    test_intersect()
    test_filter()
    test_transform_values()
}
