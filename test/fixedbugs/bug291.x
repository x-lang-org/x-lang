// run
// Copyright 2010 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// https://golang.org/issue/915

// X 0.0.1 — test/fixedbugs/bug291.x
module main

export struct T {
    x: integer,
}

let t = &T { x: 42 }

let i: any = t

let mutable tt

let mutable ok

function main() {
    if tt == nil or tt.x != 42 {
        println("BUG")
    }
}
