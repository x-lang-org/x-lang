// run
// Copyright 2014 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// Issue 8139. The x.(T) assertions used to write 1 (unexpected)
// return byte for the 0-byte return value T.

// X 0.0.1 — test/fixedbugs/issue8139.x
module main

import fmt

export struct T {}

export function (T).m() {
}

export interface M {
    function m()
}

let e: any = T {}

let i: M = T {}

let mutable b: boolean

function f1() -> integer {
    if b {
        return f1()
    }
    let z = 0x11223344
    _ = assert_as<T>(e)
    return z
}

function f2() -> integer {
    if b {
        return f1()
    }
    let z = 0x11223344
    _ = assert_as<T>(i)
    return z
}

function main() {
    let x = f1()
    let y = f2()
    if x != 0x11223344 or y != 0x11223344 {
        fmt::printf("BUG: x=%#x y=%#x, want 0x11223344 for both\n", x, y)
    }
}
