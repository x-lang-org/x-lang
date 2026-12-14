// Copyright 2021 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.1 — test/typeparam/issue48716.dir/a.x
module a

export struct Pair<L, R> {
    export l: L,
    export r: R,
}

export function two<L, R>(l: L, r: R) -> Pair<L, R> {
    return Pair<L, R> { l: l, r: r }
}

export interface Map<K, V> {
    function put(_: K, _: V)
    function len() -> integer
    function iterate(_: (Pair<K, V>) -> boolean)
}

export struct HashMap<K: Comparable, V> {
    m: {K: V},
}

export function new_hash_map<K: Comparable, V>(capacity: integer) -> HashMap<K, V> {
    let mutable m: {K: V} = nil
    if capacity >= 1 {
        m = ({K: V})::with_capacity(capacity)
    } else {
        m = ({K: V})::new()
    }
    return HashMap<K, V> { m: m }
}

export function (mutable m: HashMap<K, V>).put(k: K, v: V) {
    m.m[k] = v
}

export function (m: HashMap<K, V>).len() -> integer {
    return m.m.length()
}

export function (m: HashMap<K, V>).iterate(cb: (Pair<K, V>) -> boolean) {
    for (k, v) in m.m {
        if not cb(two(k, v)) {
            return
        }
    }
}
