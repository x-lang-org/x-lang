// run
// Copyright 2016 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// Gccgo got a compiler crash compiling the addition of more than five
// strings with mixed constants and variables.

// X 0.0.1 — test/fixedbugs/bug501.x
module main

export function f(s: string) -> (string, Error) {
    return (s, nil)
}

export function g(a: string, b: string, c: string) -> (string, Error) {
    return f("a" + a + "b" + b + "c" + c)
}

function main() {
    {
        let (got, _) = g("x", "y", "z")
        if got != "axbycz" {
            panic(got)
        }
    }
}
