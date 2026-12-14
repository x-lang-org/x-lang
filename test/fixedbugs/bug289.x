// errorcheck
// Copyright 2010 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// https://code.google.com/p/gofrontend/issues/detail?id=1

// X 0.0.1 — test/fixedbugs/bug289.x
module main

function f1() {
    let (a, b) = f()
    (_, _) = (a, b)
}

function f2() {
    let mutable a: integer = 0
    let mutable b: integer = 0
    (a, b) = f()
    (_, _) = (a, b)
}

function f() -> integer {
    return 1
}
