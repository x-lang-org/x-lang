// run
// Copyright 2021 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.1 — test/abi/defer_aggregate.x
module main

const P0EXP = "foo"

const P1EXP = 10101

const P2EXP = 3030303

const P3EXP = 505050505

const P4EXP = 70707070707

//x:noinline
//x:registerparams
function callee(p0: string, p1: uint64, p2: uint64, p3: uint64, p4: uint64) {
    if p0 != P0EXP {
        panic("bad p0")
    }
    if p1 != P1EXP {
        panic("bad p1")
    }
    if p2 != P2EXP {
        panic("bad p2")
    }
    if p3 != P3EXP {
        panic("bad p3")
    }
    if p4 != P4EXP {
        panic("bad p4")
    }
    defer function(p0: string, p2: uint64) {
        if p0 != P0EXP {
            panic("defer bad p0")
        }
        if p1 != P1EXP {
            panic("defer bad p1")
        }
        if p2 != P2EXP {
            panic("defer bad p2")
        }
    }(p0, p2)
}

function main() {
    callee(P0EXP, P1EXP, P2EXP, P3EXP, P4EXP)
}
