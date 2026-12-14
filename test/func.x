// run
// Copyright 2009 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// Test simple functions.

// X 0.0.1 — test/func.x
module main

function assertequal(is: integer, shouldbe: integer, msg: string) {
    if is != shouldbe {
        print("assertion fail", msg, "\n")
        panic(1)
    }
}

function f1() {
}

function f2(a: integer) {
}

function f3(a: integer, b: integer) -> integer {
    return a + b
}

function f4(a: integer, b: integer, c: float32) -> integer {
    return (a + b) / 2 + (c as integer)
}

function f5(a: integer) -> integer {
    return 5
}

function f6(a: integer) -> integer {
    return 6
}

function f7(a: integer) -> (integer, float32) {
    return (7, 7.0)
}

function f8(a: integer) -> (integer, float32) {
    return (8, 8.0)
}

export struct T {
    x: integer,
    y: integer,
}

function (t: &T).m10(a: integer, b: float32) -> integer {
    return (t.x + a) * (t.y + (b as integer))
}

function f9(a: integer) -> (integer, float32) {
    let mutable i: integer = 0
    let mutable f: float32 = 0.0
    i = 9
    f = 9.0
    return (i, f)
}

function main() {
    f1()
    f2(1)
    let r3 = f3(1, 2)
    assertequal(r3, 3, "3")
    let r4 = f4(0, 2, 3.0)
    assertequal(r4, 4, "4")
    let r5 = f5(1)
    assertequal(r5, 5, "5")
    let r6 = f6(1)
    assertequal(r6, 6, "6")
    let (r7, s7) = f7(1)
    assertequal(r7, 7, "r7")
    assertequal(s7 as integer, 7, "s7")
    let (r8, s8) = f8(1)
    assertequal(r8, 8, "r8")
    assertequal(s8 as integer, 8, "s8")
    let (r9, s9) = f9(1)
    assertequal(r9, 9, "r9")
    assertequal(s9 as integer, 9, "s9")
    let mutable t: &T = &T {}
    t.x = 1
    t.y = 2
    let r10 = t.m10(1, 3.0)
    assertequal(r10, 10, "10")
}
