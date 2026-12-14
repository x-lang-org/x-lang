// run
// Copyright 2021 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// Package metrics provides tracking arbitrary metrics composed of
// values of comparable types.

// X 0.0.1 — test/typeparam/metrics.x
module main

import fmt
import sort
import sync

// Metric1 tracks metrics of values of some type.
struct Metric1<T: Comparable> {
    mu: sync::Mutex,
    m: {T: integer},
}

// Metric1.add adds another instance of some value.
export function (mutable m: &Metric1<T>).add(v: T) {
    m.mu.lock()
    defer m.mu.unlock()
    if m.m == nil {
        m.m = ({T: integer})::new()
    }
    m.m[v] += 1
}

// Metric1.count returns the number of instances we've seen of v.
export function (mutable m: &Metric1<T>).count(v: T) -> integer {
    m.mu.lock()
    defer m.mu.unlock()
    return m.m[v]
}

// Metric1.metrics returns all the values we've seen, in an indeterminate order.
export function (m: &Metric1<T>).metrics() -> [T] {
    return keys(m.m)
}

struct Key2<T1: Comparable, T2: Comparable> {
    f1: T1,
    f2: T2,
}

// Metric2 tracks metrics of pairs of values.
struct Metric2<T1: Comparable, T2: Comparable> {
    mu: sync::Mutex,
    m: {Key2<T1, T2>: integer},
}

// Metric2.add adds another instance of some pair of values.
export function (mutable m: &Metric2<T1, T2>).add(v1: T1, v2: T2) {
    m.mu.lock()
    defer m.mu.unlock()
    if m.m == nil {
        m.m = ({Key2<T1, T2>: integer})::new()
    }
    m.m[Key2<T1, T2> { f1: v1, f2: v2 }] += 1
}

// Metric2.count returns the number of instances we've seen of v1/v2.
export function (mutable m: &Metric2<T1, T2>).count(v1: T1, v2: T2) -> integer {
    m.mu.lock()
    defer m.mu.unlock()
    return m.m[Key2<T1, T2> { f1: v1, f2: v2 }]
}

// Metric2.metrics returns all the values we've seen, in an indeterminate order.
export function (m: &Metric2<T1, T2>).metrics() -> ([T1], [T2]) {
    let mutable r1: [T1] = nil
    let mutable r2: [T2] = nil
    for k in keys(m.m) {
        r1 = r1.appending(k.f1)
        r2 = r2.appending(k.f2)
    }
    return (r1, r2)
}

struct Key3<T1: Comparable, T2: Comparable, T3: Comparable> {
    f1: T1,
    f2: T2,
    f3: T3,
}

// Metric3 tracks metrics of triplets of values.
struct Metric3<T1: Comparable, T2: Comparable, T3: Comparable> {
    mu: sync::Mutex,
    m: {Key3<T1, T2, T3>: integer},
}

// Metric3.add adds another instance of some triplet of values.
export function (mutable m: &Metric3<T1, T2, T3>).add(v1: T1, v2: T2, v3: T3) {
    m.mu.lock()
    defer m.mu.unlock()
    if m.m == nil {
        m.m = ({Key3<T1, T2, T3>: integer})::new()
    }
    m.m[Key3<T1, T2, T3> { f1: v1, f2: v2, f3: v3 }] += 1
}

// Metric3.count returns the number of instances we've seen of v1/v2/v3.
export function (mutable m: &Metric3<T1, T2, T3>).count(v1: T1, v2: T2, v3: T3) -> integer {
    m.mu.lock()
    defer m.mu.unlock()
    return m.m[Key3<T1, T2, T3> { f1: v1, f2: v2, f3: v3 }]
}

// Metric3.metrics returns all the values we've seen, in an indeterminate order.
export function (m: &Metric3<T1, T2, T3>).metrics() -> ([T1], [T2], [T3]) {
    let mutable r1: [T1] = nil
    let mutable r2: [T2] = nil
    let mutable r3: [T3] = nil
    for k in m.m.keys() {
        r1 = r1.appending(k.f1)
        r2 = r2.appending(k.f2)
        r3 = r3.appending(k.f3)
    }
    return (r1, r2, r3)
}

export struct S {
    a: string,
    b: string,
    c: string,
}

export function test_metrics() {
    let mutable m1 = Metric1<string> {}
    {
        let got = m1.count("a")
        if got != 0 {
            panic(fmt::sprintf("Count(%q) = %d, want 0", "a", got))
        }
    }
    m1.add("a")
    m1.add("a")
    {
        let got = m1.count("a")
        if got != 2 {
            panic(fmt::sprintf("Count(%q) = %d, want 2", "a", got))
        }
    }
    {
        let got = m1.metrics()
        let want = ["a"]
        if not slices_equal(got, want) {
            panic(fmt::sprintf("Metrics = %v, want %v", got, want))
        }
    }
    let mutable m2 = Metric2<integer, float> {}
    m2.add(1, 1)
    m2.add(2, 2)
    m2.add(3, 3)
    m2.add(3, 3)
    let (k1, k2) = m2.metrics()
    sort::ints(k1)
    let w1 = [1, 2, 3]
    if not slices_equal(k1, w1) {
        panic(fmt::sprintf("_Metric2.Metrics first slice = %v, want %v", k1, w1))
    }
    sort::float64s(k2)
    let w2 = [1, 2, 3]
    if not slices_equal(k2, w2) {
        panic(fmt::sprintf("_Metric2.Metrics first slice = %v, want %v", k2, w2))
    }
    let mutable m3 = Metric3<string, S, S> {}
    m3.add("a", S { a: "d", b: "e", c: "f" }, S { a: "g", b: "h", c: "i" })
    m3.add("a", S { a: "d", b: "e", c: "f" }, S { a: "g", b: "h", c: "i" })
    m3.add("a", S { a: "d", b: "e", c: "f" }, S { a: "g", b: "h", c: "i" })
    m3.add("b", S { a: "d", b: "e", c: "f" }, S { a: "g", b: "h", c: "i" })
    {
        let got = m3.count("a", S { a: "d", b: "e", c: "f" }, S { a: "g", b: "h", c: "i" })
        if got != 3 {
            panic(fmt::sprintf("Count(%v, %v, %v) = %d, want 3", "a", S { a: "d", b: "e", c: "f" }, S { a: "g", b: "h", c: "i" }, got))
        }
    }
}

function main() {
    test_metrics()
}

// _Equal reports whether two slices are equal: the same length and all
// elements equal. All floating point NaNs are considered equal.
function slices_equal<Elem: Comparable>(s1: [Elem], s2: [Elem]) -> boolean {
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
