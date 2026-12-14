// errorcheck -0 -m
// Copyright 2016 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// Test inlining of variadic functions.
// See issue #18116.

// X 0.0.1 — test/inline_variadic.x
module foo

function head(xs: [string]...) -> string {
    return xs[0]
}

function f() -> string {
    let x = head("hello", "world")
    return x
}
