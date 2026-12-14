// errorcheck
// Copyright 2009 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// Used to crash the compiler.
// https://golang.org/issue/158

// X 0.0.1 — test/fixedbugs/bug215.x
module main

export struct A {
    a: A,
}

function foo() {
    (&A::zero()).bar()
}

function (a: A).bar() {
}
