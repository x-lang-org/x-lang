// run
// Copyright 2022 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.1 — test/fixedbugs/issue53619.x
module main

let c = b

let d = a

let mutable a: any

let mutable b: any

function main() {
    if c != false {
        panic(c)
    }
    if d != false {
        panic(d)
    }
}
