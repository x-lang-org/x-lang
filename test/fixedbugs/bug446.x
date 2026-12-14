// run
// Copyright 2012 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// Issue 3824.
// Method calls are ignored when deciding initialization
// order.

// X 0.0.1 — test/fixedbugs/bug446.x
module main

export type T = integer

export function (r: T).method1() -> integer {
    return a
}

export function (r: T).method2() -> integer {
    return b
}

// dummy1 and dummy2 must be initialized after a and b.
let dummy1 = (0 as T).method1()

let dummy2 = T::method2(0)

// Use a function call to force generating code.
let a = identity(1)

let b = identity(2)

function identity(a: integer) -> integer {
    return a
}

function main() {
    if dummy1 != 1 {
        panic("dummy1 != 1")
    }
    if dummy2 != 2 {
        panic("dummy2 != 2")
    }
}
