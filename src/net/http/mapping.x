// Copyright 2023 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/net/http/mapping.go
module http

// A mapping is a collection of key-value pairs where the keys are unique.
// A zero mapping is empty and ready to use.
// A mapping tries to pick a representation that makes `Mapping.find` most efficient.
struct Mapping<K: Comparable, V> {
    s: [Entry<K, V>],
    m: {K: V},
}

struct Entry<K: Comparable, V> {
    key: K,
    value: V,
}

// max_slice is the maximum number of pairs for which a slice is used.
// It is a variable for benchmarking.
let max_slice: integer = 8

// Mapping.add adds a key-value pair to the mapping.
function (mutable h: &Mapping<K, V>).add(k: K, v: V) {
    if h.m == nil and h.s.length() < max_slice {
        h.s = h.s.appending(Entry<K, V> { key: k, value: v })
    } else {
        if h.m == nil {
            h.m = ({K: V})::new()
            for e in h.s {
                h.m[e.key] = e.value
            }
            h.s = nil
        }
        h.m[k] = v
    }
}

// Mapping.find returns the value corresponding to the given key.
// The second return value is false if there is no value
// with that key.
function (h: &Mapping<K, V>).find(k: K) -> (V, boolean) {
    let mutable v: V = V::zero()
    let mutable found: boolean = false
    if h == nil {
        return (v, false)
    }
    if h.m != nil {
        (v, found) = h.m[k]
        return (v, found)
    }
    for e in h.s {
        if e.key == k {
            return (e.value, true)
        }
    }
    return (v, false)
}

// Mapping.each_pair calls f for each pair in the mapping.
// If f returns false, pairs returns immediately.
function (h: &Mapping<K, V>).each_pair(f: (K, V) -> boolean) {
    if h == nil {
        return
    }
    if h.m != nil {
        for (k, v) in h.m {
            if not f(k, v) {
                return
            }
        }
    } else {
        for e in h.s {
            if not f(e.key, e.value) {
                return
            }
        }
    }
}
