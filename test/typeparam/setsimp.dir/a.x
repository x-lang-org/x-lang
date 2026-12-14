// Copyright 2021 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.1 — test/typeparam/setsimp.dir/a.x
module a

// slice_equal reports whether two slices are equal: the same length and all
// elements equal. All floating point NaNs are considered equal.
export function slice_equal<Elem: Comparable>(s1: [Elem], s2: [Elem]) -> boolean {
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

// A Set is a set of elements of some type.
export struct Set<Elem: Comparable> {
    m: {Elem: struct {}},
}

// make makes a new set.
export function make<Elem: Comparable>() -> Set<Elem> {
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
export function equal<Elem: Comparable>(s1: Set<Elem>, s2: Set<Elem>) -> boolean {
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
