// run
//x:build !wasm
// Copyright 2021 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// wasm is excluded because the compiler chatter about register abi pragma ends up
// on stdout, and causes the expected output to not match.

// X 0.0.1 — test/abi/f_ret_z_not.x
module main

import fmt

export struct Z {}

export struct NZ {
    x: integer,
    y: integer,
}

//x:noinline
function f(x: integer, y: integer) -> (Z, NZ, Z) {
    let z = Z {}
    return (z, NZ { x: x, y: y }, z)
}

//x:noinline
function g() -> (Z, NZ, Z) {
    let (a, b, c) = f(3, 4)
    return (c, b, a)
}

function main() {
    let (_, b, _) = g()
    fmt::println(b.x + b.y)
}
