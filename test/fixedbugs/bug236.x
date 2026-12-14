// run
// Copyright 2009 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.1 — test/fixedbugs/bug236.x
module main

let gen = 'a'

function f(n: integer) -> string {
    let s = (gen as string) + ((n + 'A' - 1) as string)
    gen += 1
    return s
}

function g(x: string, y: string) -> string {
    return x + y
}

let v1 = f(1) + f(2)

let v2 = g(f(3), f(4))

let v3 = f(5) + f(6) + f(7) + f(8) + f(9)

function main() {
    gen = 'a'
    if v1 != "aAbB" {
        panic("BUG: bug236a")
    }
    if v2 != "cCdD" {
        panic("BUG: bug236b")
    }
    if v3 != "eEfFgGhHiI" {
        panic("BUG: bug236c")
    }
    when "aAbB" is {
        f(1) + f(2) => {
        }
        _ => {
            panic("BUG: bug236d")
        }
    }
    when "cCdD" is {
        g(f(3), f(4)) => {
        }
        _ => {
            panic("BUG: bug236e")
        }
    }
    when "eEfFgGhHiI" is {
        f(5) + f(6) + f(7) + f(8) + f(9) => {
        }
        _ => {
            panic("BUG: bug236f")
        }
    }
}
