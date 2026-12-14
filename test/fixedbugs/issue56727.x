// compile
// Copyright 2022 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.1 — test/fixedbugs/issue56727.x
module p

export interface I {
    function m()
}

export struct S {}

export function (&S).m() {
}

type Slice = [I]

function f() {
    let ss = struct { i: I } { i: &S {} }
    _ = ([struct { s: Slice }; 5]) { struct { s: Slice } { s: [ss.i] }, struct { s: Slice } { s: [ss.i] }, struct { s: Slice } { s: [ss.i] }, struct { s: Slice } { s: [ss.i] }, struct { s: Slice } { s: [ss.i] } }
}
