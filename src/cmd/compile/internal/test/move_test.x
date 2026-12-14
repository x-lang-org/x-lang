// Copyright 2025 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/cmd/compile/internal/test/move_test.go
module test

import testing

let n: [integer; 16] = [1, 2, 3, 4, 5, 6, 7, 8, 9, 10, 11, 12, 13, 14, 15, 16]

let m: [integer; 16] = [2, 4, 6, 8, 10, 12, 14, 16, 18, 20, 22, 24, 26, 28, 30, 32]

export function test_equal(mutable t: &testing::T) {
    {
        let r = move2(n, m, 0)
        if r != n {
            t.common.fatalf("%v != %v", r, n)
        }
    }
    {
        let r = move2(n, m, 1)
        if r != m {
            t.common.fatalf("%v != %v", r, m)
        }
    }
    {
        let r = move2p(n, m, 0)
        if r != n {
            t.common.fatalf("%v != %v", r, n)
        }
    }
    {
        let r = move2p(n, m, 1)
        if r != m {
            t.common.fatalf("%v != %v", r, m)
        }
    }
}

//go:noinline
function move2(a: [integer; 16], b: [integer; 16], c: integer) -> [integer; 16] {
    let e = a
    let f = b
    let mutable d: [integer; 16] = ([integer; 16])::zero()
    if c % 2 == 0 {
        d = e
    } else {
        d = f
    }
    let r = d
    return r
}

//go:noinline
function move2p(a: [integer; 16], b: [integer; 16], c: integer) -> [integer; 16] {
    let mutable e = a
    let mutable f = b
    let mutable p: &[integer; 16] = nil
    if c % 2 == 0 {
        p = &e
    } else {
        p = &f
    }
    let r = *p
    return r
}
