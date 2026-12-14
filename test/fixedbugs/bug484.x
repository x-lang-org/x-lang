// run
// Copyright 2014 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// The liveness code used to say that, in func g, s was live
// starting at its declaration, because it appears to have its
// address taken by the closure (different s, but the parser
// gets slightly confused, a separate bug). The liveness analysis
// saw s as having its address taken but the register optimizer
// did not. This mismatch meant that s would be marked live
// (and therefore initialized) at the call to f, but the register optimizer
// would optimize away the initialization of s before f, causing the
// garbage collector to use unused data.
// The register optimizer has been changed to respect the
// same "address taken" flag that the liveness analysis uses,
// even if it cannot see any address being taken in the actual
// machine code. This is conservative but keeps the two consistent,
// which is the most important thing.

// X 0.0.1 — test/fixedbugs/bug484.x
module main

import runtime

//x:noinline
function f() -> any {
    runtime::gc()
    return nil
}

//x:noinline
function g() {
    let mutable s: any = nil
    _ = function() {
        let s = f()
        _ = s
    }
    s = f()
    useiface(s)
    useiface(s)
}

//x:noinline
function useiface(x: any) {
}

//x:noinline
function h() {
    let mutable x: [uintptr; 16] = ([uintptr; 16])::zero()
    for i in 0..<x.length() {
        x[i] = 1
    }
    useint(x[0])
    useint(x[1])
    useint(x[2])
    useint(x[3])
}

//x:noinline
function useint(x: uintptr) {
}

function main() {
    h()
    g()
}

function big(x: integer) {
    if x >= 0 {
        big(x - 1)
    }
}
