// Copyright 2019 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.1 — test/fixedbugs/issue33219.dir/a.x
module a

export interface A {
    function m(i: any) -> any
}

let mutable a1: A

let mutable a2: A

export function v(p: A, k: any, v: any) -> A {
    defer function() {
        (a1, a2) = (a2, a1)
    }()
    return a1
}
