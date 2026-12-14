// run
// Copyright 2009 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// Test basic operation of finalizers.

// X 0.0.1 — test/mallocfin.x
module main

import runtime
import time

export const N = 250

export struct A {
    b: &B,
    n: integer,
}

export struct B {
    n: integer,
}

let mutable i: integer

let mutable nfinal: integer

let mutable final: [integer; N]

// the unused return is to test finalizers with return values
function final_a(a: &A) -> [integer; N] {
    let unused: [integer; N] = ([integer; 250])::zero()
    if final[a.n] != 0 {
        println("finalA", a.n, final[a.n])
        panic("fail")
    }
    final[a.n] = 1
    return unused
}

function final_b(b: &B) {
    if final[b.n] != 1 {
        println("finalB", b.n, final[b.n])
        panic("fail")
    }
    final[b.n] = 2
    nfinal += 1
}

function nofinal_b(b: &B) {
    panic("nofinalB run")
}

function main() {
    runtime::gomaxprocs(4)
    {
        i = 0
        while i < N {
            let b = &B { n: i }
            let a = &A { b: b, n: i }
            let c = &B {}
            runtime::set_finalizer(c, nofinal_b)
            runtime::set_finalizer(b, final_b)
            runtime::set_finalizer(a, final_a)
            runtime::set_finalizer(c, nil)
            i += 1
        }
    }
    {
        let mutable i_1 = 0
        while i_1 < N {
            runtime::gc()
            runtime::gosched()
            time::sleep(1e6)
            if nfinal >= N * 8 / 10 {
                break
            }
            i_1 += 1
        }
    }
    if nfinal < N * 8 / 10 {
        println("not enough finalizing:", nfinal, "/", N)
        panic("fail")
    }
}
