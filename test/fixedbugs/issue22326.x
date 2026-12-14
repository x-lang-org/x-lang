// run
// Copyright 2019 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.1 — test/fixedbugs/issue22326.x
module main

let a = f("a")

let b = f("b")

let c = f("c")

let d = f("d")

function f(s: string, rest: [integer]...) -> integer {
    print(s)
    return 0
}

function main() {
    println()
}
