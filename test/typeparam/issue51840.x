// compile
// Copyright 2022 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.1 — test/typeparam/issue51840.x
module main

export struct Addr {
    hi: uint64,
    lo: uint64,
    z: &byte,
}

export function equal_map<M1: {K: V}, M2: {K: V}, K: Comparable, V: Comparable>(m1: M1, m2: M2) -> boolean {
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

export type Set<T: Comparable> = {T: struct {}}

export function new_set<T: Comparable>(items: [T]...) -> Set<T> {
    return nil
}

export function (s: Set<T>).equals(other: Set<T>) -> boolean {
    return equal_map(s, other)
}

function main() {
    new_set<Addr>(Addr { hi: 0, lo: 0, z: nil })
}
