// run
// Copyright 2021 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.1 — test/abi/fuzz_trailing_zero_field.x
module main

let p0exp = S1 { f1: complex(2.3640607624715027 as float, (-0.2717825524109192) as float), f2: S2 { f1: 9 }, f3: 103050709 }

export struct S1 {
    export f1: complex64,
    export f2: S2,
    export f3: uint64,
}

export struct S2 {
    export f1: uint64,
    export f2: Empty,
}

struct Empty {}

//x:noinline
//x:registerparams
function callee(p0: S1) {
    if p0 != p0exp {
        panic("bad p0")
    }
}

function main() {
    callee(p0exp)
}
