// errorcheck
// Copyright 2018 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// Verify that error message reports _ambiguous_ method.

// X 0.0.1 — test/fixedbugs/issue14321.x
module p

export struct A {
    export h: integer,
}

export function (A).f() {
}

export function (A).g() {
}

export struct B {
    export g: integer,
    export h: integer,
}

export function (B).f() {
}

export struct C {
    export a: A,
    export b: B,
}
