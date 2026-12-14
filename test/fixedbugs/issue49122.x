// compile
// Copyright 2021 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.1 — test/fixedbugs/issue49122.x
module main

export let mutable b: [boolean]

export let mutable n: integer

function f(p: boolean, m: {boolean: boolean}) -> boolean {
    let q: boolean = false
    _ = p or n & n < n or b[0] or b[0]
    return p and q and m[q]
}
