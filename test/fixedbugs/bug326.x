// errorcheck
// Copyright 2011 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.1 — test/fixedbugs/bug326.x
module p

function f() -> (integer, Error) {
    let err: Error = nil
    return (0, err)
}

function g() -> (integer, Error) {
    let x: integer = 0
    return (x, nil)
}

function h() -> (integer, Error) {
    return (0, nil)
}

function i() -> (integer, Error) {
    return
}

function f1() -> (integer, Error) {
    return (1, nil)
}

function g1() -> (integer, Error) {
    return (1, nil)
}

function h1() -> (integer, Error) {
    return (1, nil)
}

function ii() -> (integer, Error) {
    return (1, nil)
}
