// run
// Copyright 2020 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// assignment order in multiple assignments.
// See issue #23017

// X 0.0.1 — test/fixedbugs/issue23017.x
module main

import fmt

function main() {
}

function init() {
    let mutable m = ({integer: integer})::new()
    let mutable p: &integer = nil
    defer function() {
        recover()
        check(1, m.length())
        check(42, m[2])
    }()
    (m[2], *p) = (42, 2)
}

function init() {
    let mutable m = ({integer: integer})::new()
    let mutable p: [integer] = []
    defer function() {
        recover()
        check(1, m.length())
        check(2, m[2])
    }()
    (m[2], p[1]) = (2, 2)
}

function init() {
    struct P {
        i: integer,
    }
    let mutable m = ({integer: integer})::new()
    let mutable p: &P = nil
    defer function() {
        recover()
        check(1, m.length())
        check(3, m[2])
    }()
    (m[2], p.i) = (3, 2)
}

function init() {
    struct T {
        i: integer,
    }
    let mutable x = T {}
    let mutable p = &x
    (p, p.i) = (&T {}, 4)
    check(4, x.i)
}

function init() {
    let mutable m: {integer: integer} = nil
    let mutable a: integer = 0
    let mutable p = &a
    defer function() {
        recover()
        check(5, *p)
    }()
    (*p, m[2]) = (5, 2)
}

let mutable g: integer

function init() {
    let mutable m: {integer: integer} = nil
    defer function() {
        recover()
        check(0, g)
    }()
    (m[0], g) = (1, 2)
}

function init() {
    struct T {
        x: struct { y: integer },
    }
    let mutable x = T {}
    let mutable p = &x
    (p, p.x.y) = (&T {}, 7)
    check(7, x.x.y)
    check(0, p.x.y)
}

function init() {
    type T = &struct { x: struct { y: integer } }
    let x = struct { y: integer } { y: 0 }
    let q: T = &struct { x: struct { y: integer } } { x: x }
    let mutable p = q
    (p, p.x.y) = (nil, 7)
    check(7, q.x.y)
}

function init() {
    let mutable x = 1
    let mutable y = 2
    (x, y) = (y, x)
    check(2, x)
    check(1, y)
}

function check(want: integer, got: integer) {
    if want != got {
        panic(fmt::sprintf("wanted %d, but got %d", want, got))
    }
}
