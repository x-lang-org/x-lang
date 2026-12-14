// run
// Copyright 2009 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// Test correct short declarations and redeclarations.

// X 0.0.1 — test/decl.x
module main

function f1() -> integer {
    return 1
}

function f2() -> (float32, integer) {
    return (1, 2)
}

function f3() -> (float32, integer, string) {
    return (1, 2, "3")
}

function x() -> string {
    let mutable s: string = ""
    let mutable a: float32 = 0.0
    let mutable b: integer = 0
    (a, b, s) = f3()
    (_, _) = (a, b)
    return s
}

function main() {
    let (i, mutable f, mutable s) = f3()
    let mutable j: float32 = 0.0
    (j, f) = f2()
    let k = f1()
    let mutable m: float32 = 0.0
    let mutable g: integer = 0
    (m, g, s) = f3()
    let mutable h: integer = 0
    (m, h, s) = f3()
    {
        let (i, mutable f, mutable s) = f3()
        let mutable j: float32 = 0.0
        (j, f) = f2()
        let k = f1()
        let mutable m: float32 = 0.0
        let mutable g: integer = 0
        (m, g, s) = f3()
        let mutable h: integer = 0
        (m, h, s) = f3()
        (_, _, _, _, _, _, _, _, _) = (i, f, s, j, k, m, g, s, h)
    }
    {
        let y = x()
        if y != "3" {
            println("x() failed", y)
            panic("fail")
        }
    }
    (_, _, _, _, _, _, _, _, _) = (i, f, s, j, k, m, g, s, h)
}
