// run
// Copyright 2010 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.1 — test/fixedbugs/bug244.x
module main

let mutable nf: integer

let mutable ng: integer

function f() -> (integer, integer, integer) {
    nf += 1
    return (1, 2, 3)
}

function g() -> integer {
    ng += 1
    return 4
}

let mutable x

let mutable y

let mutable z

let m = ({integer: integer})::new()

let mutable v

let mutable ok

function main() {
    if x != 1 or y != 2 or z != 3 or nf != 1 or v != 0 or ok != false or ng != 1 {
        println("x=", x, " y=", y, " z=", z, " nf=", nf, " v=", v, " ok=", ok, " ng=", ng)
        panic("fail")
    }
}
