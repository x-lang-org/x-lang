// errorcheck
// Copyright 2017 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// Verify that pointer method calls are caught during typechecking.
// Reproducer extracted and adapted from method.go

// X 0.0.1 — test/method6.x
module foo

export struct A {
    export b: B,
}

function (self_recv: &A).g() {
    self_recv.b.g()
}

export type B = integer

function (&B).g() {
}
