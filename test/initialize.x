// run
// Copyright 2009 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// Test initialization of package-level variables.

// X 0.0.1 — test/initialize.x
module main

import fmt
import reflect

export struct S {
    export a: integer,
    export b: integer,
    export c: integer,
    export x: integer,
    export y: integer,
    export z: integer,
}

export struct T {
    export s: S,
}

let a1 = S { a: 0, b: 0, c: 0, x: 1, y: 2, z: 3 }

let b1 = S { x: 1, z: 3, y: 2 }

let a2 = S { a: 0, b: 0, c: 0, x: 0, y: 0, z: 0 }

let b2 = S {}

let a3 = T { s: S { a: 1, b: 2, c: 3, x: 0, y: 0, z: 0 } }

let b3 = T { s: S { a: 1, b: 2, c: 3 } }

let a4 = &([byte; 16]) { 0, 0, 0, 0, 1, 1, 1, 1, 0, 0, 0, 0, 1, 1, 0, 0 }

let b4 = &([byte; 16]) { 0, 0, 0, 0, 1, 1, 1, 1, 0, 0, 0, 0, 1, 1, 0, 0 }

let a5 = &([byte; 16]) { 1, 0, 0, 0, 1, 1, 1, 1, 0, 0, 0, 0, 1, 1, 0, 0 }

let b5 = &([byte; 16]) { 1, 0, 0, 0, 1, 1, 1, 1, 0, 0, 0, 0, 1, 1, 0, 0 }

let a6 = &([byte; 16]) { 1, 0, 0, 0, 1, 1, 1, 1, 0, 0, 0, 0, 1, 1, 0, 0 }

let b6 = &([byte; 16]) { 1, 0, 0, 0, 1, 1, 1, 1, 0, 0, 0, 0, 1, 1, 0, 0 }

function f7(ch: Channel<integer>) -> [Channel<integer>; 2] {
    return ([Channel<integer>; 2]) { ch, ch }
}

let a7 = f7(Channel<integer>::new())

function f8(m: {string: string}) -> [{string: string}; 2] {
    return ([{string: string}; 2]) { m, m }
}

function m8(mutable m: [{string: string}; 2]) -> string {
    m[0]["def"] = "ghi"
    return m[1]["def"]
}

let a8 = f8(({string: string})::new())

let a9 = f8({ "abc": "def" })

function f10(s: &S) -> [&S; 2] {
    return ([&S; 2]) { s, s }
}

let a10 = f10(&S {})

let a11 = f10(&S { x: 1 })

function f12(b: [byte]) -> [[byte]; 2] {
    return ([[byte]; 2]) { b, b }
}

let a12 = f12("hello" as [byte])

let a13 = f12([1, 2, 3])

let a14 = f12(([byte])::with_length(1))

function f15(b: [character]) -> [[character]; 2] {
    return ([[character]; 2]) { b, b }
}

let a15 = f15("hello" as [character])

let a16 = f15([1, 2, 3])

export struct Same {
    a: any,
    b: any,
}

let same: [Same] = [
    Same { a: a1, b: b1 }, Same { a: a2, b: b2 }, Same { a: a3, b: b3 }, Same { a: a4, b: b4 },
    Same { a: a5, b: b5 }, Same { a: a6, b: b6 }, Same { a: a7[0] == a7[1], b: true },
    Same { a: m8(a8) == "ghi", b: true }, Same { a: m8(a9) == "ghi", b: true },
    Same { a: a10[0] == a10[1], b: true }, Same { a: a11[0] == a11[1], b: true },
    Same { a: &a12[0][0] == &a12[1][0], b: true },
    Same { a: &a13[0][0] == &a13[1][0], b: true },
    Same { a: &a14[0][0] == &a14[1][0], b: true },
    Same { a: &a15[0][0] == &a15[1][0], b: true }, Same { a: &a16[0][0] == &a16[1][0], b: true }
]

function main() {
    let mutable ok = true
    for (i, s) in same {
        if not reflect::deep_equal(s.a, s.b) {
            ok = false
            fmt::printf("#%d not same: %v and %v\n", i + 1, s.a, s.b)
        }
    }
    if not ok {
        fmt::println("BUG: test/initialize")
    }
}
