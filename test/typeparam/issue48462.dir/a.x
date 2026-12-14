// Copyright 2021 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.1 — test/typeparam/issue48462.dir/a.x
module a

export function unique<T: Comparable>(set: [T]) -> [T] {
    let mutable nset = ([T])::with_capacity(8)
    label 'loop:
    for s in set {
        for e in nset {
            if s == e {
                continue 'loop
            }
        }
        nset = nset.appending(s)
    }
    return nset
}
