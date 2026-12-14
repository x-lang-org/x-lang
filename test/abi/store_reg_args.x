// run
// Copyright 2021 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// When the function Store an Arg and also use it in another place,
// be sure not to generate duplicated OpArgXXXReg values, which confuses
// the register allocator.

// X 0.0.1 — test/abi/store_reg_args.x
module main

//x:noinline
//x:registerparams
export function f(x: float32, y: float32) {
    if x < 0 {
        panic("FAIL")
    }
    g = ([float32; 4]) { x, y, x, y }
}

let mutable g: [float32; 4]

function main() {
    f(1, 2)
    if g[0] != 1 or g[1] != 2 or g[2] != 1 or g[3] != 2 {
        panic("FAIL")
    }
}
