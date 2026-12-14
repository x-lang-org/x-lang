// run
// Copyright 2026 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.1 — test/fixedbugs/issue78081.x
module main

import runtime

function main() {
    runtime::gomaxprocs(2)
    let c = Channel<boolean>::new()
    {
        let mutable i = 0
        while i < 16 {
            concurrently { function() {
                let mutable b: [byte] = nil
                for _ in 0..<100000 {
                    f(&b)
                }
                c.send(true)
            }() }
            i += 1
        }
    }
    {
        let mutable i = 0
        while i < 16 {
            c.receive()
            i += 1
        }
    }
}

let n: integer = 64

//x:noinline
function f(mutable sink: &[byte]) {
    use_stack(64)
    let x = ([integer])::with_length_and_capacity(n, 128)
    _ = x.extend(([integer])::with_length(128 - n))
    *sink = ([byte])::with_length(1024)
}

//x:noinline
function use_stack(depth: integer) {
    let b: [integer; 128] = ([integer; 128])::zero()
    if depth == b[depth % b.length()] {
        return
    }
    use_stack(depth - 1)
}
