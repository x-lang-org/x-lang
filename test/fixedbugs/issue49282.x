// compile
// Copyright 2021 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.1 — test/fixedbugs/issue49282.x
module p

//x:noinline
function g(d: uintptr, a: [integer], m: [integer], s: struct { a: integer, b: integer, c: integer, d: integer, e: integer }, u: uint) {
    _ = a
    _ = m
    _ = s
    function() {
        {
            let mutable i = 0
            while i < 5 {
                _ = a
                _ = m
                (_, _) = (s, s)
                i += 1
            }
        }
    }()
}

export let one: float = 1.0

function f(d: uintptr) {
    let a: [integer] = nil
    let m: [integer] = nil
    let s = struct { a: integer, b: integer, c: integer, d: integer, e: integer } {}
    g(d, a, m, s, one as uint)
    defer function() -> uint {
        return 0
    }()
}

let mutable d: uintptr

function h() {
    f(d)
}
