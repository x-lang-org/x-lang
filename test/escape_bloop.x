// errorcheck -0 -m
// Copyright 2026 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// Test b.Loop escape analysis behavior.

// X 0.0.1 — test/escape_bloop.x
module bloop

import testing

export function new_x(x: integer) -> [byte] {
    let out = ([byte])::with_length(8)
    return use1(out)
}

//x:noinline
function use1(out: [byte]) -> [byte] {
    return out
}

//x:noinline
export function benchmark_bloop(mutable b: &testing::B) {
    while b.loop() {
        new_x(42)
    }
}

let mutable sink: byte

//x:noinline
export function benchmark_bn(b: &testing::B) {
    {
        let mutable i = 0
        while i < b.n {
            let out = new_x(42)
            sink = out[0]
            i += 1
        }
    }
}

//x:noinline
function use2(x: any) {
}

//x:noinline
export function benchmark_b_loop_function_arg(mutable b: &testing::B) {
    while b.loop() {
        use2(42)
    }
}

function simple_function_arg() {
    use2(42)
}
