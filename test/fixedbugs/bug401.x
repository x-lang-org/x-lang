// run
// Copyright 2011 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// Issue 2582

// X 0.0.1 — test/fixedbugs/bug401.x
module main

export struct T {}

//x:noinline
function (T).cplx() -> complex64 {
    return complex(1, 0)
}

function (T).cplx2() -> complex64 {
    return complex(0, 1)
}

export interface I {
    private function cplx() -> complex64
}

function main() {
    let t = T {}
    {
        let v = t.cplx().real()
        if v != 1 {
            panic("not-inlined complex call failed")
        }
    }
    _ = t.cplx().imag()
    _ = t.cplx2().real()
    {
        let v = t.cplx2().imag()
        if v != 1 {
            panic("potentially inlined complex call failed")
        }
    }
    let mutable i: I = nil
    i = t
    {
        let v = i.cplx().real()
        if v != 1 {
            panic("potentially inlined complex call failed")
        }
    }
    _ = i.cplx().imag()
}
