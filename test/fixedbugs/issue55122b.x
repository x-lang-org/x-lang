// run
// Copyright 2022 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.1 — test/fixedbugs/issue55122b.x
module main

function main() {
    {
        let mutable i = 0
        while i < 10000 {
            h(i)
            sink = ([byte])::with_length(1024)
            i += 1
        }
    }
}

function h(iter: integer) {
    let mutable x: [byte; 32] = ([byte; 32])::zero()
    {
        let mutable i = 0
        while i < 32 {
            x[i] = 99
            i += 1
        }
    }
    g(&x)
    if x == ([byte; 32])::zero() {
        return
    }
    {
        let mutable i = 0
        while i < 32 {
            println(x[i])
            i += 1
        }
    }
    panic(iter)
}

//x:noinline
function g(x: any) {
    when x is {
        &[byte; 32] as e => {
            let c: [byte; 32] = ([byte; 32])::zero()
            *e = c
        }
        &[&byte; 3] as e => {
            let c: [&byte; 3] = ([&byte; 3])::zero()
            *e = c
        }
    }
}

let mutable sink: [byte]
