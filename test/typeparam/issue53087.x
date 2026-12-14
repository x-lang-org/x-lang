// run
// Copyright 2022 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.1 — test/typeparam/issue53087.x
module main

import fmt

export interface I {
    function m()
}

export struct S {
    str: string,
}

export function (s: &S).m() {
}

export struct CloningMap<K: Comparable, V> {
    inner: {K: V},
}

export function (cm: CloningMap<K, V>).with(key: K, value: V) -> CloningMap<K, V> {
    let mutable result = clone_bad(cm.inner)
    result[key] = value
    return CloningMap<K, V> { inner: result }
}

export function clone_bad<M: {K: V}, K: Comparable, V>(m: M) -> M {
    let mutable r = M::with_capacity(m.length())
    for (k, v) in m {
        r[k] = v
    }
    return r
}

function main() {
    let s1 = &S { str: "one" }
    let s2 = &S { str: "two" }
    let mutable m = CloningMap<string, I> { inner: ({string: I})::new() }
    m = m.with("a", s1)
    m = m.with("b", s2)
    let (it, found) = m.inner["a"]
    if not found {
        panic("a not found")
    }
    {
        let (_, ok) = try_as<&S>(it)
        if not ok {
            panic(fmt::sprintf("got %T want *main.S", it))
        }
    }
}
