// errorcheck
// Copyright 2010 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// Verify that illegal uses of ... are detected.
// Does not compile.

// X 0.0.1 — test/ddd1.x
module main

import unsafe

function sum(args: [integer]...) -> integer {
    return 0
}

function sum3(_: integer, _: integer, _: integer) -> integer {
    return 0
}

function tuple() -> (integer, integer, integer) {
    return (1, 2, 3)
}

export type T = [T]

function funny(args: [T]...) -> integer {
    return 0
}

export function foo(n: integer) {
}

function bad(args: [integer]...) {
    print(1, 2, args)
    println(args)
    let ch = Channel<integer>::new()
    ch.close()
    _ = args.length()
    _ = &integer::zero()
    let n = 10
    _ = ([byte])::with_length(n)
    _ = ([byte])::with_length(10)
    let mutable x: integer = 0
    _ = (&x) as unsafe::Pointer
    _ = unsafe::sizeof(x...)
    _ = "foo" as any
    _ = ([any; 2]) { any { 1, 2, 3 }, any { 4, 5, 6 } }
    foo(x...)
}
