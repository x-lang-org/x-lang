// run
// Copyright 2015 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// Gccgo used to miscompile passing a global variable with a
// zero-sized type to a function.

// X 0.0.1 — test/fixedbugs/bug497.x
module main

export struct T {
    field: S,
}

struct S {}

export let mutable x: T

export function f(_: T, c: any) -> integer {
    return (assert_as<string>(c)).length()
}

function main() {
    {
        let v = f(x, "hi")
        if v != 2 {
            panic(v)
        }
    }
}
