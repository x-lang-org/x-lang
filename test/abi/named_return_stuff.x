// run
//x:build !wasm
// Copyright 2021 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// wasm is excluded because the compiler chatter about register abi pragma ends up
// on stdout, and causes the expected output to not match.

// X 0.0.1 — test/abi/named_return_stuff.x
module main

import fmt

let mutable sink: &string

let mutable y: integer

//x:registerparams
//x:noinline
export function f(a: &integer, b: &integer, c: &integer) -> integer {
    let mutable x: integer = 0
    x = *a
    g(&x)
    x += *b
    g(&x)
    x += *c
    g(&x)
    return x
}

//x:registerparams
//x:noinline
export function g(x: &integer) {
    y += *x
    fmt::println("y = ", y)
}

//x:registerparams
//x:noinline
export function x() {
    *sink += " !!!!!!!!!!!!!!!"
}

//x:registerparams
//x:noinline
export function h(s: string, t: string) -> string {
    let mutable result: string = ""
    result = "Aloha! " + s + " " + t
    sink = &result
    let mutable r = ""
    if s.length() <= t.length() {
        r = "OKAY! "
        x()
    }
    return r + result
}

//x:registerparams
//x:noinline
export function k(s: string, t: string) -> string {
    let mutable result: string = ""
    result = "Aloha! " + s + " " + t
    let mutable r = ""
    if s.length() <= t.length() {
        r = "OKAY! "
        x()
    }
    return r + result
}

function main() {
    let mutable a = 1
    let mutable b = 4
    let mutable c = 16
    let x = f(&a, &b, &c)
    fmt::printf("x = %d\n", x)
    let mutable y = h("Hello", "World!")
    fmt::println("len(y) =", y.length())
    fmt::println("y =", y)
    let mutable z = h("Hello", "Pal!")
    fmt::println("len(z) =", z.length())
    fmt::println("z =", z)
    fmt::println()
    y = k("Hello", "World!")
    fmt::println("len(y) =", y.length())
    fmt::println("y =", y)
    z = k("Hello", "Pal!")
    fmt::println("len(z) =", z.length())
    fmt::println("z =", z)
}
