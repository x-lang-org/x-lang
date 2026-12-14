// run
// Copyright 2022 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.1 — test/fixedbugs/issue50672.x
module main

let ok = false

function f() -> (integer, integer) -> integer {
    ok = true
    return function(_: integer, _: integer) -> integer {
        return 0
    }
}

function g() -> (integer, integer) {
    if not ok {
        panic("FAIL")
    }
    return (0, 0)
}

function main() {
    f1()
    f2()
    f3()
    f4()
}

function f1() {
    let mutable ok = false
    let f = function() -> (integer, integer) -> unit {
        ok = true
        return function(_: integer, _: integer) {
        }
    }
    let g = function() -> (integer, integer) {
        if not ok {
            panic("FAIL")
        }
        return (0, 0)
    }
    f()(g())
}

export struct S {}

function (S).f(_: integer, _: integer) {
}

function f2() {
    let mutable ok = false
    let f = function() -> S {
        ok = true
        return S {}
    }
    let g = function() -> (integer, integer) {
        if not ok {
            panic("FAIL")
        }
        return (0, 0)
    }
    f().f(g())
}

function f3() {
    let mutable ok = false
    let f = function() -> [(integer, integer) -> unit] {
        ok = true
        return [function(_: integer, _: integer) {
        }]
    }
    let g = function() -> (integer, integer) {
        if not ok {
            panic("FAIL")
        }
        return (0, 0)
    }
    f()[0](g())
}

export struct G<T> {}

function (G<T>).f(_: integer, _: integer) {
}

function f4() {
    let mutable ok = false
    let f = function() -> G<integer> {
        ok = true
        return G<integer> {}
    }
    let g = function() -> (integer, integer) {
        if not ok {
            panic("FAIL")
        }
        return (0, 0)
    }
    f().f(g())
}
