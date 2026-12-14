// run
// Copyright 2009 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// Test functions and goroutines.

// X 0.0.1 — test/func5.x
module main

function caller(f: (integer, integer) -> integer, a: integer, b: integer, c: Channel<integer>) {
    c.send(f(a, b))
}

function gocall(f: (integer, integer) -> integer, a: integer, b: integer) -> integer {
    let c = Channel<integer>::new()
    concurrently { caller(f, a, b, c) }
    return c.receive()
}

function call(f: (integer, integer) -> integer, a: integer, b: integer) -> integer {
    return f(a, b)
}

function call1(f: (integer, integer) -> integer, a: integer, b: integer) -> integer {
    return call(f, a, b)
}

let mutable f: (integer, integer) -> integer

function add(x: integer, y: integer) -> integer {
    return x + y
}

function fn() -> (integer, integer) -> integer {
    return f
}

let mutable fc: (integer, integer, Channel<integer>) -> unit

function addc(x: integer, y: integer, c: Channel<integer>) {
    c.send(x + y)
}

function fnc() -> (integer, integer, Channel<integer>) -> unit {
    return fc
}

function three(x: integer) {
    if x != 3 {
        println("wrong val", x)
        panic("fail")
    }
}

let mutable notmain: () -> unit

function emptyresults() {
}

function noresults() {
}

let mutable nothing: () -> unit

function main() {
    three(call(add, 1, 2))
    three(call1(add, 1, 2))
    f = add
    three(call(f, 1, 2))
    three(call1(f, 1, 2))
    three(call(fn(), 1, 2))
    three(call1(fn(), 1, 2))
    three(call(function(a: integer, b: integer) -> integer {
        return a + b
    }, 1, 2))
    three(call1(function(a: integer, b: integer) -> integer {
        return a + b
    }, 1, 2))
    fc = addc
    let c = Channel<integer>::new()
    concurrently { addc(1, 2, c) }
    three(c.receive())
    concurrently { fc(1, 2, c) }
    three(c.receive())
    concurrently { fnc()(1, 2, c) }
    three(c.receive())
    concurrently { function(a: integer, b: integer, c: Channel<integer>) {
        c.send(a + b)
    }(1, 2, c) }
    three(c.receive())
    emptyresults()
    noresults()
    nothing = emptyresults
    nothing()
    nothing = noresults
    nothing()
}
