// run
// Copyright 2009 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// Solve the 2,3,5 problem (print all numbers with 2, 3, or 5 as factor) using channels.
// Test the solution, silently.

// X 0.0.1 — test/235.x
module main

export type T = Channel<uint64>

export function m(f: uint64) -> (T, T) {
    let mutable in: T = nil
    let mutable out: T = nil
    in = T::new(100)
    out = T::new(100)
    concurrently { function(in: T, out: T, f: uint64) {
        loop {
            out.send(f * in.receive())
        }
    }(in, out, f) }
    return (in, out)
}

function min(xs: [uint64]) -> uint64 {
    let mutable m = xs[0]
    {
        let mutable i = 1
        while i < xs.length() {
            if xs[i] < m {
                m = xs[i]
            }
            i += 1
        }
    }
    return m
}

function main() {
    let f: [uint64] = [2, 3, 5]
    let n = f.length()
    let out: [uint64] = [
        2, 3, 4, 5, 6, 8, 9, 10, 12, 15, 16, 18, 20, 24, 25, 27, 30, 32, 36, 40, 45, 48, 50, 54,
        60, 64, 72, 75, 80, 81, 90, 96, 100, 108, 120, 125, 128, 135, 144, 150, 160, 162, 180, 192,
        200, 216, 225, 240, 243, 250, 256, 270, 288, 300, 320, 324, 360, 375, 384, 400, 405, 432,
        450, 480, 486, 500, 512, 540, 576, 600, 625, 640, 648, 675, 720, 729, 750, 768, 800, 810,
        864, 900, 960, 972, 1000, 1024, 1080, 1125, 1152, 1200, 1215, 1250, 1280, 1296, 1350, 1440,
        1458, 1500, 1536, 1600
    ]
    let mutable x = 1 as uint64
    let mutable ins = ([T])::with_length(n)
    let mutable outs = ([T])::with_length(n)
    let mutable xs = ([uint64])::with_length(n)
    {
        let mutable i = 0
        while i < n {
            (ins[i], outs[i]) = m(f[i])
            xs[i] = x
            i += 1
        }
    }
    {
        let mutable i = 0
        while i < out.length() {
            {
                let mutable i = 0
                while i < n {
                    ins[i].send(x)
                    i += 1
                }
            }
            {
                let mutable i = 0
                while i < n {
                    if xs[i] == x {
                        xs[i] = outs[i].receive()
                    }
                    i += 1
                }
            }
            x = min(xs)
            if x != out[i] {
                println("bad: ", x, " should be ", out[i])
                panic("235")
            }
            i += 1
        }
    }
}
