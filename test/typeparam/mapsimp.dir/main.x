// Copyright 2021 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.1 — test/typeparam/mapsimp.dir/main.x
module main

import "./a"
import fmt
import math
import sort

let m1 = { 1: 2, 2: 4, 4: 8, 8: 16 }

let m2 = { 1: "2", 2: "4", 4: "8", 8: "16" }

export function test_keys() {
    let want = [1, 2, 4, 8]
    let got1 = a::keys(m1)
    sort::ints(got1)
    if not a::slice_equal(got1, want) {
        panic(fmt::sprintf("a.Keys(%v) = %v, want %v", m1, got1, want))
    }
    let got2 = a::keys(m2)
    sort::ints(got2)
    if not a::slice_equal(got2, want) {
        panic(fmt::sprintf("a.Keys(%v) = %v, want %v", m2, got2, want))
    }
}

export function test_values() {
    let got1 = a::values(m1)
    let want1 = [2, 4, 8, 16]
    sort::ints(got1)
    if not a::slice_equal(got1, want1) {
        panic(fmt::sprintf("a.Values(%v) = %v, want %v", m1, got1, want1))
    }
    let got2 = a::values(m2)
    let want2 = ["16", "2", "4", "8"]
    sort::strings(got2)
    if not a::slice_equal(got2, want2) {
        panic(fmt::sprintf("a.Values(%v) = %v, want %v", m2, got2, want2))
    }
}

export function test_equal() {
    if not a::equal(m1, m1) {
        panic(fmt::sprintf("a.Equal(%v, %v) = false, want true", m1, m1))
    }
    if a::equal(m1, nil) {
        panic(fmt::sprintf("a.Equal(%v, nil) = true, want false", m1))
    }
    if a::equal(nil, m1) {
        panic(fmt::sprintf("a.Equal(nil, %v) = true, want false", m1))
    }
    if not a::equal<integer, integer>(nil, nil) {
        panic("a.Equal(nil, nil) = false, want true")
    }
    {
        let ms = { 1: 2 }
        if a::equal(m1, ms) {
            panic(fmt::sprintf("a.Equal(%v, %v) = true, want false", m1, ms))
        }
    }
    let mf = { 1: 0, 2: math::nan() }
    if a::equal(mf, mf) {
        panic(fmt::sprintf("a.Equal(%v, %v) = true, want false", mf, mf))
    }
}

export function test_copy() {
    let mutable m2 = a::copy(m1)
    if not a::equal(m1, m2) {
        panic(fmt::sprintf("a.Copy(%v) = %v, want %v", m1, m2, m1))
    }
    m2[16] = 32
    if a::equal(m1, m2) {
        panic(fmt::sprintf("a.Equal(%v, %v) = true, want false", m1, m2))
    }
}

export function test_add() {
    let mc = a::copy(m1)
    a::add(mc, mc)
    if not a::equal(mc, m1) {
        panic(fmt::sprintf("a.Add(%v, %v) = %v, want %v", m1, m1, mc, m1))
    }
    a::add(mc, { 16: 32 })
    let want = { 1: 2, 2: 4, 4: 8, 8: 16, 16: 32 }
    if not a::equal(mc, want) {
        panic(fmt::sprintf("a.Add result = %v, want %v", mc, want))
    }
}

export function test_sub() {
    let mutable mc = a::copy(m1)
    a::sub(mc, mc)
    if mc.length() > 0 {
        panic(fmt::sprintf("a.Sub(%v, %v) = %v, want empty map", m1, m1, mc))
    }
    mc = a::copy(m1)
    a::sub(mc, { 1: 0 })
    let want = { 2: 4, 4: 8, 8: 16 }
    if not a::equal(mc, want) {
        panic(fmt::sprintf("a.Sub result = %v, want %v", mc, want))
    }
}

export function test_intersect() {
    let mc = a::copy(m1)
    a::intersect(mc, mc)
    if not a::equal(mc, m1) {
        panic(fmt::sprintf("a.Intersect(%v, %v) = %v, want %v", m1, m1, mc, m1))
    }
    a::intersect(mc, { 1: 0, 2: 0 })
    let want = { 1: 2, 2: 4 }
    if not a::equal(mc, want) {
        panic(fmt::sprintf("a.Intersect result = %v, want %v", mc, want))
    }
}

export function test_filter() {
    let mc = a::copy(m1)
    a::filter(mc, function(_: integer, _: integer) -> boolean {
        return true
    })
    if not a::equal(mc, m1) {
        panic(fmt::sprintf("a.Filter(%v, true) = %v, want %v", m1, mc, m1))
    }
    a::filter(mc, function(k: integer, v: integer) -> boolean {
        return k < 3
    })
    let want = { 1: 2, 2: 4 }
    if not a::equal(mc, want) {
        panic(fmt::sprintf("a.Filter result = %v, want %v", mc, want))
    }
}

export function test_transform_values() {
    let mc = a::copy(m1)
    a::transform_values(mc, function(i: integer) -> integer {
        return i / 2
    })
    let want = { 1: 1, 2: 2, 4: 4, 8: 8 }
    if not a::equal(mc, want) {
        panic(fmt::sprintf("a.TransformValues result = %v, want %v", mc, want))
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
