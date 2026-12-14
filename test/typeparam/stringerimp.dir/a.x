// Copyright 2021 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.1 — test/typeparam/stringerimp.dir/a.x
module a

export interface Stringer {
    function string() -> string
}

export function stringify<T: Stringer>(s: [T]) -> [string] {
    let mutable ret: [string] = nil
    for v in s {
        ret = ret.appending(v.string())
    }
    return ret
}
