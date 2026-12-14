// errorcheck
// Copyright 2014 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// Check for cycles in the method value of a value returned from a function call.

// X 0.0.1 — test/fixedbugs/issue6703m.x
module funcmethvalue

export type T = integer

function (T).m() -> integer {
    _ = x
    return 0
}

function f() -> T {
    return 0 as T
}

let mutable t: T

let x = f().m
