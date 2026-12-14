// Copyright 2013 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.1 — test/fixedbugs/issue6295.dir/p1.x
module p1

import "./p0"

export interface T1 {
    // satisfies: p0::T0
    private function m1()
}

export struct S1 {
    export s0: p0::S0,
}

function (S1).m1() {
}

export function new_t0() -> p0::T0 {
    return S1 {}
}

export function new_t1() -> T1 {
    return S1 {}
}
