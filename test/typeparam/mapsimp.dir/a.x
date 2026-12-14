// Copyright 2021 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.1 — test/typeparam/mapsimp.dir/a.x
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

// keys returns the keys of the map m.
// The keys will be an indeterminate order.
export function keys<K: Comparable, V>(m: {K: V}) -> [K] {
    let mutable r = ([K])::with_capacity(m.length())
    for k in m.keys() {
        r = r.appending(k)
    }
    return r
}

// values returns the values of the map m.
// The values will be in an indeterminate order.
export function values<K: Comparable, V>(m: {K: V}) -> [V] {
    let mutable r = ([V])::with_capacity(m.length())
    for v in m.values() {
        r = r.appending(v)
    }
    return r
}

// equal reports whether two maps contain the same key/value pairs.
// Values are compared using ==.
export function equal<K: Comparable, V: Comparable>(m1: {K: V}, m2: {K: V}) -> boolean {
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
export function copy<K: Comparable, V>(m: {K: V}) -> {K: V} {
    let mutable r = ({K: V})::with_capacity(m.length())
    for (k, v) in m {
        r[k] = v
    }
    return r
}

// add adds all key/value pairs in m2 to m1. Keys in m2 that are already
// present in m1 will be overwritten with the value in m2.
export function add<K: Comparable, V>(mutable m1: {K: V}, m2: {K: V}) {
    for (k, v) in m2 {
        m1[k] = v
    }
}

// sub removes all keys in m2 from m1. Keys in m2 that are not present
// in m1 are ignored. The values in m2 are ignored.
export function sub<K: Comparable, V>(m1: {K: V}, m2: {K: V}) {
    for k in m2.keys() {
        m1.remove(k)
    }
}

// intersect removes all keys from m1 that are not present in m2.
// Keys in m2 that are not in m1 are ignored. The values in m2 are ignored.
export function intersect<K: Comparable, V>(m1: {K: V}, m2: {K: V}) {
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
export function filter<K: Comparable, V>(m: {K: V}, f: (K, V) -> boolean) {
    for (k, v) in m {
        if not f(k, v) {
            m.remove(k)
        }
    }
}

// transform_values applies f to each value in m. The keys remain unchanged.
export function transform_values<K: Comparable, V>(mutable m: {K: V}, f: (V) -> V) {
    for (k, v) in m {
        m[k] = f(v)
    }
}
