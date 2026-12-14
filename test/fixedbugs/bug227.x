// run
// Copyright 2009 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.1 — test/fixedbugs/bug227.x
module main

let mutable nf: integer

let x = f()

let y = f()

let z = f()

let m = { "a": "A" }

let mutable a

let mutable aok

let mutable b

let mutable bok

function look(s: string) -> (string, boolean) {
    let (x, ok) = m[s]
    return (x, ok)
}

function f() -> integer {
    nf += 1
    return nf
}

function main() {
    if nf != 3 or x != 1 or y != 2 or z != 3 {
        println("nf=", nf, " x=", x, " y=", y)
        panic("fail")
    }
    if a != "A" or aok != true or b != "" or bok != false {
        println("a=", a, " aok=", aok, " b=", b, " bok=", bok)
        panic("fail")
    }
}
