// run
// Copyright 2021 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.1 — test/typeparam/issue48453.x
module main

//x:noinline
export function copy_map<M, K: Comparable, V>(m: M) -> M {
    let mutable out = M::with_capacity(m.length())
    for (k, v) in m {
        out[k] = v
    }
    return out
}

function main() {
    let m: {&string: integer} = nil
    copy_map(m)
}
