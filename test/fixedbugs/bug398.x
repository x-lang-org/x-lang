// errorcheck
// Copyright 2012 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// Used to crash compiler in interface type equality check.
// (This test used to have problems - see #15596.)

// X 0.0.1 — test/fixedbugs/bug398.x
module p

export interface I1 {
    function f() -> interface { I1 }
}

export interface I2 {
    function f() -> interface { I2 }
}

export let mutable v1: I1

export let mutable v2: I2

export function f() -> boolean {
    return v1 == v2
}

interface I1_inner {
    function f() -> interface { I1_inner }
}

interface I2_inner {
    function f() -> interface { I2_inner }
}

let mutable v1_inner: I1_inner

let mutable v2_inner: I2_inner

function f_inner() -> boolean {
    return v1_inner == v2_inner
}
