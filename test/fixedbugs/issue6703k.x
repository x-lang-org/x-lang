// errorcheck
// Copyright 2014 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// Check for cycles in a method value.

// X 0.0.1 — test/fixedbugs/issue6703k.x
module methvalue

export type T = integer

function (T).m() -> integer {
    _ = x
    return 0
}

let mutable t: T

let x = t.m
