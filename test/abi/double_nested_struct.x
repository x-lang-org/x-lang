// run
//x:build !wasm
// Copyright 2021 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// wasm is excluded because the compiler chatter about register abi pragma ends up
// on stdout, and causes the expected output to not match.

// X 0.0.1 — test/abi/double_nested_struct.x
module main

import fmt

let mutable sink: &string

struct StringPair {
    a: string,
    b: string,
}

struct StringPairPair {
    x: StringPair,
    y: StringPair,
}

//x:registerparams
//x:noinline
export function h(spp: StringPairPair) -> string {
    return spp.x.a + " " + spp.x.b + " " + spp.y.a + " " + spp.y.b
}

//x:registerparams
//x:noinline
export function g(a: string, b: string, c: string, d: string) -> StringPairPair {
    return StringPairPair { x: StringPair { a: a, b: b }, y: StringPair { a: c, b: d } }
}

function main() {
    let spp = g("this", "is", "a", "test")
    let s = h(spp)
    got_vs_want(s, "this is a test")
}

function got_vs_want(got: string, want: string) {
    if got != want {
        fmt::printf("FAIL, got %s, wanted %s\n", got, want)
    }
}
