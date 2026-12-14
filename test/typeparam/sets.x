// run
// Copyright 2021 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.1 — test/typeparam/sets.x
module main

import fmt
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

// A _Set is a set of elements of some type.
struct Set<Elem: Comparable> {
    m: {Elem: struct {}},
}

// make makes a new set.
function make<Elem: Comparable>() -> Set<Elem> {
    return Set<Elem> { m: ({Elem: struct {}})::new() }
}

// Set.add adds an element to a set.
export function (mutable s: Set<Elem>).add(v: Elem) {
    s.m[v] = struct {}
}

// Set.delete removes an element from a set. If the element is not present
// in the set, this does nothing.
export function (s: Set<Elem>).delete(v: Elem) {
    s.m.remove(v)
}

// Set.contains reports whether v is in the set.
export function (s: Set<Elem>).contains(v: Elem) -> boolean {
    let (_, ok) = s.m[v]
    return ok
}

// Set.len returns the number of elements in the set.
export function (s: Set<Elem>).len() -> integer {
    return s.m.length()
}

// Set.values returns the values in the set.
// The values will be in an indeterminate order.
export function (s: Set<Elem>).values() -> [Elem] {
    let mutable r = ([Elem])::with_capacity(s.m.length())
    for v in s.m.keys() {
        r = r.appending(v)
    }
    return r
}

// equal reports whether two sets contain the same elements.
function equal<Elem: Comparable>(s1: Set<Elem>, s2: Set<Elem>) -> boolean {
    if s1.m.length() != s2.m.length() {
        return false
    }
    for v1 in s1.m.keys() {
        if not s2.contains(v1) {
            return false
        }
    }
    return true
}

// Set.copy returns a copy of s.
export function (s: Set<Elem>).copy() -> Set<Elem> {
    let mutable r = Set<Elem> { m: ({Elem: struct {}})::with_capacity(s.m.length()) }
    for v in s.m.keys() {
        r.m[v] = struct {}
    }
    return r
}

// Set.add_set adds all the elements of s2 to s.
export function (mutable s: Set<Elem>).add_set(s2: Set<Elem>) {
    for v in s2.m.keys() {
        s.m[v] = struct {}
    }
}

// Set.sub_set removes all elements in s2 from s.
// Values in s2 that are not in s are ignored.
export function (s: Set<Elem>).sub_set(s2: Set<Elem>) {
    for v in s2.m.keys() {
        s.m.remove(v)
    }
}

// Set.intersect removes all elements from s that are not present in s2.
// Values in s2 that are not in s are ignored.
export function (s: Set<Elem>).intersect(s2: Set<Elem>) {
    for v in s.m.keys() {
        if not s2.contains(v) {
            s.m.remove(v)
        }
    }
}

// Set.iterate calls f on every element in the set.
export function (s: Set<Elem>).iterate(f: (Elem) -> unit) {
    for v in s.m.keys() {
        f(v)
    }
}

// Set.filter deletes any elements from s for which f returns false.
export function (s: Set<Elem>).filter(f: (Elem) -> boolean) {
    for v in s.m.keys() {
        if not f(v) {
            s.m.remove(v)
        }
    }
}

export function test_set() {
    let s1 = make<integer>()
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
    if not slice_equal(vals, w1) {
        panic(fmt::sprintf("(%v).Values() == %v, want %v", s1, vals, w1))
    }
}

export function test_equal() {
    let s1 = make<string>()
    let s2 = make<string>()
    if not equal(s1, s2) {
        panic(fmt::sprintf("_Equal(%v, %v) = false, want true", s1, s2))
    }
    s1.add("hello")
    s1.add("world")
    {
        let got = s1.len()
        if got != 2 {
            panic(fmt::sprintf("(%v).Len() == %d, want 2", s1, got))
        }
    }
    if equal(s1, s2) {
        panic(fmt::sprintf("_Equal(%v, %v) = true, want false", s1, s2))
    }
}

export function test_copy() {
    let s1 = make<float>()
    s1.add(0)
    let s2 = s1.copy()
    if not equal(s1, s2) {
        panic(fmt::sprintf("_Equal(%v, %v) = false, want true", s1, s2))
    }
    s1.add(1)
    if equal(s1, s2) {
        panic(fmt::sprintf("_Equal(%v, %v) = true, want false", s1, s2))
    }
}

export function test_add_set() {
    let s1 = make<integer>()
    s1.add(1)
    s1.add(2)
    let s2 = make<integer>()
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
    if not equal(s1, s2) {
        panic(fmt::sprintf("_Equal(%v, %v) = false, want true", s1, s2))
    }
}

export function test_sub_set() {
    let s1 = make<integer>()
    s1.add(1)
    s1.add(2)
    let s2 = make<integer>()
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
        if not slice_equal(vals, want) {
            panic(fmt::sprintf("after SubSet got %v, want %v", vals, want))
        }
    }
}

export function test_intersect() {
    let s1 = make<integer>()
    s1.add(1)
    s1.add(2)
    let s2 = make<integer>()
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
        if not slice_equal(vals, want) {
            panic(fmt::sprintf("after Intersect got %v, want %v", vals, want))
        }
    }
}

export function test_iterate() {
    let s1 = make<integer>()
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
    let s1 = make<integer>()
    s1.add(1)
    s1.add(2)
    s1.add(3)
    s1.filter(function(v: integer) -> boolean {
        return v % 2 == 0
    })
    {
        let vals = s1.values()
        let want = [2]
        if not slice_equal(vals, want) {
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
