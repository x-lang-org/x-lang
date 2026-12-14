// compile
// Copyright 2019 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.1 — test/fixedbugs/issue31010.x
module p

let mutable x: integer

let mutable xs: [integer]

extern function a(_: [integer]) -> (integer, Error)

function b() -> (integer, Error) {
    return a(xs.appending(x))
}

extern function c(_: integer, _: Error) -> (integer, Error)

function d() -> (integer, Error) {
    return c(b())
}
