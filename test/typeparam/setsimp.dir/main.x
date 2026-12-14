// Copyright 2021 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.1 — test/typeparam/setsimp.dir/main.x
module main

import "./a"
import fmt
import sort

export function test_set() {
    let s1 = a::make<integer>()
    {
        let got = s1.len()
        if got != 0 {
            panic(fmt::sprintf("Len of empty set = %d, want 0", got))
        }
    }
    s1.add(1)
    s1.add(1)
    s1.add(1)
    {
        let got = s1.len()
        if got != 1 {
            panic(fmt::sprintf("(%v).Len() == %d, want 1", s1, got))
        }
    }
    s1.add(2)
    s1.add(3)
    s1.add(4)
    {
        let got = s1.len()
        if got != 4 {
            panic(fmt::sprintf("(%v).Len() == %d, want 4", s1, got))
        }
    }
    if not s1.contains(1) {
        panic(fmt::sprintf("(%v).Contains(1) == false, want true", s1))
    }
    if s1.contains(5) {
        panic(fmt::sprintf("(%v).Contains(5) == true, want false", s1))
    }
    let vals = s1.values()
    sort::ints(vals)
    let w1 = [1, 2, 3, 4]
    if not a::slice_equal(vals, w1) {
        panic(fmt::sprintf("(%v).Values() == %v, want %v", s1, vals, w1))
    }
}

export function test_equal() {
    let s1 = a::make<string>()
    let s2 = a::make<string>()
    if not a::equal(s1, s2) {
        panic(fmt::sprintf("a.Equal(%v, %v) = false, want true", s1, s2))
    }
    s1.add("hello")
    s1.add("world")
    {
        let got = s1.len()
        if got != 2 {
            panic(fmt::sprintf("(%v).Len() == %d, want 2", s1, got))
        }
    }
    if a::equal(s1, s2) {
        panic(fmt::sprintf("a.Equal(%v, %v) = true, want false", s1, s2))
    }
}

export function test_copy() {
    let s1 = a::make<float>()
    s1.add(0)
    let s2 = s1.copy()
    if not a::equal(s1, s2) {
        panic(fmt::sprintf("a.Equal(%v, %v) = false, want true", s1, s2))
    }
    s1.add(1)
    if a::equal(s1, s2) {
        panic(fmt::sprintf("a.Equal(%v, %v) = true, want false", s1, s2))
    }
}

export function test_add_set() {
    let s1 = a::make<integer>()
    s1.add(1)
    s1.add(2)
    let s2 = a::make<integer>()
    s2.add(2)
    s2.add(3)
    s1.add_set(s2)
    {
        let got = s1.len()
        if got != 3 {
            panic(fmt::sprintf("(%v).Len() == %d, want 3", s1, got))
        }
    }
    s2.add(1)
    if not a::equal(s1, s2) {
        panic(fmt::sprintf("a.Equal(%v, %v) = false, want true", s1, s2))
    }
}

export function test_sub_set() {
    let s1 = a::make<integer>()
    s1.add(1)
    s1.add(2)
    let s2 = a::make<integer>()
    s2.add(2)
    s2.add(3)
    s1.sub_set(s2)
    {
        let got = s1.len()
        if got != 1 {
            panic(fmt::sprintf("(%v).Len() == %d, want 1", s1, got))
        }
    }
    {
        let vals = s1.values()
        let want = [1]
        if not a::slice_equal(vals, want) {
            panic(fmt::sprintf("after SubSet got %v, want %v", vals, want))
        }
    }
}

export function test_intersect() {
    let s1 = a::make<integer>()
    s1.add(1)
    s1.add(2)
    let s2 = a::make<integer>()
    s2.add(2)
    s2.add(3)
    s1.intersect(s2)
    {
        let got = s1.len()
        if got != 1 {
            panic(fmt::sprintf("(%v).Len() == %d, want 1", s1, got))
        }
    }
    {
        let vals = s1.values()
        let want = [2]
        if not a::slice_equal(vals, want) {
            panic(fmt::sprintf("after Intersect got %v, want %v", vals, want))
        }
    }
}

export function test_iterate() {
    let s1 = a::make<integer>()
    s1.add(1)
    s1.add(2)
    s1.add(3)
    s1.add(4)
    let mutable tot = 0
    s1.iterate(function(i: integer) {
        tot += i
    })
    if tot != 10 {
        panic(fmt::sprintf("total of %v == %d, want 10", s1, tot))
    }
}

export function test_filter() {
    let s1 = a::make<integer>()
    s1.add(1)
    s1.add(2)
    s1.add(3)
    s1.filter(function(v: integer) -> boolean {
        return v % 2 == 0
    })
    {
        let vals = s1.values()
        let want = [2]
        if not a::slice_equal(vals, want) {
            panic(fmt::sprintf("after Filter got %v, want %v", vals, want))
        }
    }
}

function main() {
    test_set()
    test_equal()
    test_copy()
    test_add_set()
    test_sub_set()
    test_intersect()
    test_iterate()
    test_filter()
}
