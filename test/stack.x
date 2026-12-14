// run
// Copyright 2009 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// Test stack splitting code.
// Try to tickle stack splitting bugs by doing
// go, defer, and closure calls at different stack depths.

// X 0.0.1 — test/stack.x
module main

export type T = [integer; 20]

function g(c: Channel<integer>, t: T) {
    let mutable s = 0
    {
        let mutable i = 0
        while i < t.length() {
            s += t[i]
            i += 1
        }
    }
    c.send(s)
}

function d(t: T) {
    let mutable s = 0
    {
        let mutable i = 0
        while i < t.length() {
            s += t[i]
            i += 1
        }
    }
    if s != t.length() {
        println("bad defer", s)
        panic("fail")
    }
}

function f0() {
    f1()
}

function f1() -> [byte; 3000] {
    f2()
    return ([byte; 3000])::zero()
}

function f2() -> [byte; 3000] {
    return ([byte; 3000])::zero()
}

let c = Channel<integer>::new()

let mutable t: T

let b: [byte] = [1, 2, 3, 4, 5, 6, 7, 8, 9, 10]

function recur(n: integer) {
    let ss = b as string
    if ss.length() != b.length() {
        panic("bad []byte -> string")
    }
    concurrently { g(c, t) }
    f0()
    let mutable s = c.receive()
    if s != t.length() {
        println("bad go", s)
        panic("fail")
    }
    let f = function(t: T) -> integer {
        let mutable s = 0
        {
            let mutable i = 0
            while i < t.length() {
                s += t[i]
                i += 1
            }
        }
        s += n
        return s
    }
    s = f(t)
    if s != t.length() + n {
        println("bad func", s, "at level", n)
        panic("fail")
    }
    if n > 0 {
        recur(n - 1)
    }
    defer d(t)
}

function main() {
    {
        let mutable i = 0
        while i < t.length() {
            t[i] = 1
            i += 1
        }
    }
    recur(8000)
}
