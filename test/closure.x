// run
// Copyright 2009 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// Test the behavior of closures.

// X 0.0.1 — test/closure.x
module main

import runtime

let c = Channel<integer>::new()

function check(a: [integer]) {
    {
        let mutable i = 0
        while i < a.length() {
            let n = c.receive()
            if n != a[i] {
                println("want", a[i], "got", n, "at", i)
                panic("fail")
            }
            i += 1
        }
    }
}

function f() {
    let mutable i: integer = 0
    let mutable j: integer = 0
    i = 1
    j = 2
    let f = function() {
        c.send(i)
        i = 4
        let g = function() {
            c.send(i)
            c.send(j)
        }
        g()
        c.send(i)
    }
    j = 5
    f()
}

// Accumulator generator
function accum(mutable n: integer) -> (integer) -> integer {
    return function(i: integer) -> integer {
        n += i
        return n
    }
}

function g(a: (integer) -> integer, b: (integer) -> integer) {
    c.send(a(2))
    c.send(b(3))
    c.send(a(4))
    c.send(b(5))
}

function h() {
    let mutable x8: byte = 100
    let mutable x64: int64 = 200
    c.send(x8 as integer)
    c.send(x64 as integer)
    let f = function(z: integer) {
        let g = function() {
            c.send(x8 as integer)
            c.send(x64 as integer)
            c.send(z)
        }
        g()
        c.send(x8 as integer)
        c.send(x64 as integer)
        c.send(z as integer)
    }
    x8 = 101
    x64 = 201
    f(500)
}

function newfunc() -> (integer) -> integer {
    return function(x: integer) -> integer {
        return x
    }
}

function main() {
    runtime::gomaxprocs(1)
    let mutable fail: boolean = false
    concurrently { f() }
    check([1, 4, 5, 4])
    let a = accum(0)
    let b = accum(1)
    concurrently { g(a, b) }
    check([2, 4, 6, 9])
    concurrently { h() }
    check([100, 200, 101, 201, 500, 101, 201, 500])
    let memstats = &runtime::MemStats {}
    runtime::read_mem_stats(memstats)
    let n0 = memstats.mallocs
    let x = newfunc()
    let y = newfunc()
    if x(1) != 1 or y(2) != 2 {
        println("newfunc returned broken funcs")
        fail = true
    }
    runtime::read_mem_stats(memstats)
    if n0 != memstats.mallocs {
        println("newfunc allocated unexpectedly")
        fail = true
    }
    ff(1)
    if fail {
        panic("fail")
    }
}

function ff(x: integer) {
    call(function() {
        _ = x
    })
}

function call(_: () -> unit) {
}
