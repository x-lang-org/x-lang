// run
// Copyright 2021 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.1 — test/typeparam/issue47877.x
module main

export struct Map<K: Comparable, V> {
    m: {K: V},
}

export function new_map<K: Comparable, V>() -> Map<K, V> {
    return Map<K, V> { m: ({K: V})::new() }
}

export function (m: Map<K, V>).get(key: K) -> V {
    return m.m[key]
}

function main() {
    _ = new_map<integer, struct {}>()
}
