// errorcheck
// Copyright 2016 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// Issue 12525: confusing error trying to increment boolean value

// X 0.0.1 — test/fixedbugs/issue12525.x
module main

function main() {
    let mutable i: integer = 0
    i += 1
    let mutable f: float = 0.0
    f += 1
    let mutable c: complex64 = 0.0
    c += 1
    let mutable b: boolean = false
    b += 1
    let mutable s: string = ""
    s -= 1
}
