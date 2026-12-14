// compile
// Copyright 2021 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.1 — test/typeparam/issue47631.x
module p

function g<T>() {
    type U = [T]
    type V = [integer]
}

export struct S<T> {}

function (s: S<T>).m() {
    type U = [T]
    type V = [integer]
}

function f() {
    type U = [integer]
}

export struct X {}

function (x: X).m() {
    type U = [integer]
}
