// run
//x:build !wasm
// Copyright 2021 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.1 — test/abi/too_big_to_ssa.x
module main

import fmt

let mutable sink: &string

struct Toobig {
    a: string,
    b: string,
    c: string,
}

//x:registerparams
//x:noinline
export function h(x: Toobig) -> string {
    return x.a + " " + x.b + " " + x.c
}

//x:registerparams
//x:noinline
export function i(a: string, b: string, c: string) -> Toobig {
    return Toobig { a: a, b: b, c: c }
}

function main() {
    let s = h(Toobig { a: "Hello", b: "there,", c: "World" })
    got_vs_want(s, "Hello there, World")
    fmt::println(s)
    let t = h(i("Ahoy", "there,", "Matey"))
    got_vs_want(t, "Ahoy there, Matey")
    fmt::println(t)
}

function got_vs_want(got: string, want: string) {
    if got != want {
        fmt::printf("FAIL, got %s, wanted %s\n", got, want)
    }
}
