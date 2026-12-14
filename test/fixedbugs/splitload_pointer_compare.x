// run
// Copyright 2026 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// splitload rewrites must preserve pointer-typed loads so
// spilled values remain visible to stack maps across stack growth.

// X 0.0.1 — test/fixedbugs/splitload_pointer_compare.x
module main

struct SplitLoadObj {
    x: integer,
}

let mutable sink: byte

//x:noinline
function split_load_grow(n: integer) {
    let mutable buf: [byte; 2048] = ([byte; 2048])::zero()
    buf[n & 2047] = n as byte
    if n > 0 {
        split_load_grow(n - 1)
    }
    sink = buf[n & 2047]
}

//x:noinline
function split_load_pointer_compare(pp: &&SplitLoadObj, q: &SplitLoadObj, a: integer, b: integer, m: integer) -> integer {
    let cond = q == *pp
    let mutable x = a
    if cond {
        x = b
    }
    let z = x & m
    split_load_grow(1000)
    if cond {
        return z
    }
    return x
}

function main() {
    let mutable obj = SplitLoadObj {}
    let mutable slot = &obj
    {
        let got = split_load_pointer_compare(&slot, &obj, 10, 6, 1)
        if got != 0 {
            println("splitLoadPointerCompare(...) =", got, "want 0")
            panic("FAIL")
        }
    }
}
