// run
// Copyright 2009 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// Test communication with multiple simultaneous goroutines.

// X 0.0.1 — test/ken/chan1.x
module main

import runtime

export const N = 1000

export const M = 10

export const W = 2

let mutable h: [integer; N]

function r(c: Channel<integer>, m: integer) {
    loop {
        wait race {
            let r = c.receive() => {
                if h[r] != 1 {
                    println("r", "m=", m, "r=", r, "h=", h[r])
                    panic("fail")
                }
                h[r] = 2
            }
        }
    }
}

function s(c: Channel<integer>) {
    {
        let mutable n = 0
        while n < N {
            let r = n
            if h[r] != 0 {
                println("s")
                panic("fail")
            }
            h[r] = 1
            c.send(r)
            n += 1
        }
    }
}

function main() {
    let c = Channel<integer>::new(W)
    {
        let mutable m = 0
        while m < M {
            concurrently { r(c, m) }
            runtime::gosched()
            m += 1
        }
    }
    runtime::gosched()
    runtime::gosched()
    s(c)
}
