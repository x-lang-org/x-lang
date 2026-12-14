// run
// Copyright 2016 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.1 — test/fixedbugs/issue17640.x
module main

import fmt

let mutable results: string

export struct TwoInts {
    x: integer,
    y: integer,
}

function f(x: integer) -> integer {
    results = results + fmt::sprintf("_%d", x)
    return x
}

function main() {
    _ = ([integer; 19]) { f(0), f(1), f(2), 6, 7, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0 }
    _ = ([integer; 2]) { f(3), f(4) }
    _ = TwoInts { y: f(6), x: f(5) }
    _ = { f(f(9) + 1): f(8), 0: f(7), f(22): -1 }
    if results != "_1_0_2_4_3_6_5_9_10_8_7_22" {
        fmt::printf("unexpected: %s\n", results)
        panic("fail")
    }
}
