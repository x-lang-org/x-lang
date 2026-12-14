// run
// Copyright 2021 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.1 — test/abi/convT64_criteria.x
module main

import fmt

export struct MyStruct {
    export f0: [float; 0],
    export f1: byte,
    export f2: int16,
    _pad0: struct { export f0: uint32 },
}

function main() {
    let p0 = MyStruct { f0: ([float; 0])::zero(), f1: 27 as byte, f2: 9887 as int16 }
    fmt::println(p0)
}
