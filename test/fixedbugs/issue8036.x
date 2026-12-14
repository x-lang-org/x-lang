// run
// Copyright 2014 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// Issue 8036. Stores necessary for stack scan being eliminated as redundant by optimizer.

// X 0.0.1 — test/fixedbugs/issue8036.x
module main

import runtime

export struct T {
    export x: &integer,
    export y: &integer,
    export z: &integer,
}

export type TI = [uintptr; 3]

//x:noinline
export function g() -> TI {
    let mutable t: TI = TI::zero()
    t[0] = 1
    t[1] = 2
    t[2] = 3
    return t
}

//x:noinline
export function f() -> T {
    let mutable t = T {}
    t.x = newint()
    t.y = t.x
    t.z = t.y
    return t
}

function newint() -> &integer {
    runtime::gc()
    return nil
}

function main() {
    g()
    f()
}
