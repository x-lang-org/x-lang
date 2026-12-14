// run
// Copyright 2021 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// Bug: in (*bb).d, the value to be returned was not allocated to
// a register that satisfies its register mask.

// X 0.0.1 — test/abi/result_regalloc.x
module main

struct Bb {
    r: float,
    x: [float],
}

//x:noinline
export function b(r: float, x: [float]) -> I {
    return Bb { r: r, x: x }
}

function (b: Bb).d() -> (integer, integer) {
    if b.r == 0 {
        return (0, b.x.length())
    }
    return (b.x.length(), b.x.length())
}

export interface I {
    private function d() -> (integer, integer)
}

export function d(r: I) -> (integer, integer) {
    return r.d()
}

//x:noinline
export function f() -> (integer, integer) {
    let r = 1 as float
    let x = [0, 1, 2]
    let b_1 = b(r, x)
    return d(b_1)
}

function main() {
    let (x, y) = f()
    if x != 3 or y != 3 {
        panic("FAIL")
    }
}
