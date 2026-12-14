// run
// Copyright 2018 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// Issue 26495: gccgo produces incorrect order of evaluation
// for expressions involving &&, || subexpressions.

// X 0.0.1 — test/fixedbugs/issue26495.x
module main

let mutable i_inner: integer

function checkorder(order: integer) {
    if i_inner != order {
        panic("FAIL: wrong evaluation order")
    }
    i_inner += 1
}

export function a() -> boolean {
    checkorder(1)
    return true
}

export function b() -> boolean {
    checkorder(2)
    return true
}

export function c() -> boolean {
    checkorder(5)
    return false
}

export function d() -> boolean {
    panic("FAIL: D should not be called")
}

export function e() -> integer {
    checkorder(3)
    return 0
}

export function f() -> integer {
    checkorder(0)
    return 0
}

export function g(_: boolean) -> integer {
    checkorder(9)
    return 0
}

export function h(_: integer, _: boolean, _: integer) -> integer {
    checkorder(7)
    return 0
}

export function i(_: integer) -> boolean {
    checkorder(8)
    return true
}

export function j() -> integer {
    checkorder(4)
    return 0
}

export function k() -> integer {
    checkorder(6)
    return 0
}

export function l() -> integer {
    checkorder(10)
    return 0
}

function main() {
    _ = f() + g(a() and b() and i(e() + h(j(), c() and d(), k()))) + l()
}
