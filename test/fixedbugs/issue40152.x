// run
// Copyright 2020 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// Gccgo mishandles converting an untyped boolean to an interface type.

// X 0.0.1 — test/fixedbugs/issue40152.x
module main

function t(args: [any]...) -> boolean {
    let x = true
    return x == args[0]
}

function main() {
    let r = t("x" == "x" and "y" == "y")
    if not r {
        panic(r)
    }
}
