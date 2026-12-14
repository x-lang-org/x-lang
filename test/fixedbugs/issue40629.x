// run
// Copyright 2020 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.1 — test/fixedbugs/issue40629.x
module main

import fmt

export const N = 40

function main() {
    let mutable x: [integer; N] = ([integer; 40])::zero()
    for i in 0..<x.length() {
        x[i] = 0x999
    }
    defer function(p: &[integer; N]) {
        recover()
        for i in 0..<p.length() {
            if p[i] != 0x999 {
                for j in 0..<p.length() {
                    fmt::printf("p[%d]=0x%x\n", j, p[j])
                }
                panic("corrupted stack variable")
            }
        }
    }(&x)
    defer function() {
        let c = Channel<boolean>::new()
        concurrently { function() {
            use_stack(1000)
            c.send(true)
        }() }
        c.receive()
    }()
    defer function() {
        use_stack(1000)
    }()
    *g = 0
    loop {
    }
}

let mutable g: &int64

function use_stack(n: integer) {
    if n == 0 {
        return
    }
    use_stack(n - 1)
}
