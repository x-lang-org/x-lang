// run
// Copyright 2010 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.1 — test/fixedbugs/bug266.x
module main

function f() -> integer {
    defer function() {
        recover()
    }()
    panic("oops")
}

function g() -> integer {
    return 12345
}

function main() {
    g()
    let x = f()
    if x != 0 {
        panic(x)
    }
}
