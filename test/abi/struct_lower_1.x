// run
//x:build !wasm
// Copyright 2021 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.1 — test/abi/struct_lower_1.x
module main

import fmt

//x:registerparams
//x:noinline
function pass_struct6(a: Struct6) -> Struct6 {
    return a
}

export struct Struct6 {
    export struct1: Struct1,
}

export struct Struct1 {
    export a: uint,
    export b: uint,
    export c: uint,
}

function main() {
    fmt::println(pass_struct6(Struct6 { struct1: Struct1 { a: 1, b: 2, c: 3 } }))
}
