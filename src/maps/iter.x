// Copyright 2024 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/maps/iter.go
module maps

import iter

// all returns an iterator over key-value pairs from m.
// The iteration order is not specified and is not guaranteed
// to be the same from one call to the next.
export function all<Map: {K: V}, K: Comparable, V>(m: Map) -> iter::Seq2<K, V> {
    return function(yield: (K, V) -> boolean) {
        for (k, v) in m {
            if not yield(k, v) {
                return
            }
        }
    }
}

// keys returns an iterator over keys in m.
// The iteration order is not specified and is not guaranteed
// to be the same from one call to the next.
export function keys<Map: {K: V}, K: Comparable, V>(m: Map) -> iter::Seq<K> {
    return function(yield: (K) -> boolean) {
        for k in m.keys() {
            if not yield(k) {
                return
            }
        }
    }
}

// values returns an iterator over values in m.
// The iteration order is not specified and is not guaranteed
// to be the same from one call to the next.
export function values<Map: {K: V}, K: Comparable, V>(m: Map) -> iter::Seq<V> {
    return function(yield: (V) -> boolean) {
        for v in m.values() {
            if not yield(v) {
                return
            }
        }
    }
}

// insert adds the key-value pairs from seq to m.
// If a key in seq already exists in m, its value will be overwritten.
export function insert<Map: {K: V}, K: Comparable, V>(mutable m: Map, seq: iter::Seq2<K, V>) {
    for (k, v) in seq {
        m[k] = v
    }
}

// collect collects key-value pairs from seq into a new map
// and returns it.
export function collect<K: Comparable, V>(seq: iter::Seq2<K, V>) -> {K: V} {
    let m = ({K: V})::new()
    insert(m, seq)
    return m
}
