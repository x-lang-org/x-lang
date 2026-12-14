// run
//x:build !wasm
// Copyright 2021 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// wasm is excluded because the compiler chatter about register abi pragma ends up
// on stdout, and causes the expected output to not match.

// X 0.0.1 — test/abi/struct_3_string_input.x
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

function main() {
    let s = h(Toobig { a: "Hello", b: "there,", c: "World" })
    got_vs_want(s, "Hello there, World")
}

function got_vs_want(got: string, want: string) {
    if got != want {
        fmt::printf("FAIL, got %s, wanted %s\n", got, want)
    }
}
