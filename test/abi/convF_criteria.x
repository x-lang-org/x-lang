// run
// Copyright 2021 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.1 — test/abi/convF_criteria.x
module main

import fmt

struct MyStruct {
    export f0: [struct {}; 0],
    export f1: float32,
}

struct MyStruct2 {
    export f0: [struct {}; 0],
    export f1: float32,
    export f2: [struct {}; 0],
}

function main() {
    let x = MyStruct { f1: -1.25 }
    fmt::println(x)
    let x2 = MyStruct2 { f1: -7.97 }
    fmt::println(x2)
}
