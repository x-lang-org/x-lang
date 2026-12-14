// run
// Copyright 2020 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// Issue #43480: ICE on large uint64 constants in switch cases.

// X 0.0.1 — test/fixedbugs/issue43480.x
module main

function is_pow10(x: uint64) -> boolean {
    when x is {
        1e0 | 1e1 | 1e2 | 1e3 | 1e4 | 1e5 | 1e6 | 1e7 | 1e8 | 1e9 | 1e10 | 1e11 | 1e12 | 1e13 | 1e14 | 1e15 | 1e16 | 1e17 | 1e18 | 1e19 => {
            return true
        }
    }
    return false
}

function main() {
    let mutable x: uint64 = 1
    loop {
        if not is_pow10(x) or is_pow10(x - 1) or is_pow10(x + 1) {
            panic(x)
        }
        let next = x * 10
        if next / 10 != x {
            break
        }
        x = next
    }
}
