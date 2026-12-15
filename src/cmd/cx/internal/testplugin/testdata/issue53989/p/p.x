// Copyright 2022 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

module p

import fmt
import runtime

let mutable y: integer

//x:noinline
export function square(mutable x: integer) {
    let mutable pc0: [uintptr; 1] = ([uintptr; 1])::zero()
    let mutable pc1: [uintptr; 1] = ([uintptr; 1])::zero()
    runtime::callers(1, pc0[..])
    when x is {
        1 => {
            y = 1
        }
        2 => {
            y = 4
        }
        3 => {
            y = 9
        }
        4 => {
            y = 16
        }
        5 => {
            y = 25
        }
        6 => {
            y = 36
        }
        7 => {
            y = 49
        }
        8 => {
            y = 64
        }
        _ => {
            panic("too large")
        }
    }
    runtime::callers(1, pc1[..])
    if (pc1[0] < pc0[0]) or (pc1[0] > (pc0[0] + 1000000)) {
        fmt::printf("jump across DSO boundary. pc0=%x, pc1=%x\n", pc0[0], pc1[0])
        panic("FAIL")
    }
    if y != (x * x) {
        fmt::printf("x=%d y=%d!=%d\n", x, y, x * x)
        panic("FAIL")
    }
}
