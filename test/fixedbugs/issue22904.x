// errorcheck
// Copyright 2017 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// Issue 22904: Make sure the compiler emits a proper error message about
// invalid recursive types rather than crashing.

// X 0.0.1 — test/fixedbugs/issue22904.x
module p

struct A {
    b: B,
}

struct B {
    a: A,
}

let mutable x: any

function f() {
    x = A {}
}
