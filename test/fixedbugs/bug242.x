// run
// Copyright 2010 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// Test order of evaluation in tuple assignments.

// X 0.0.1 — test/fixedbugs/bug242.x
module main

let i: byte = 0

let mutable a: [byte; 30]

function f() -> &byte {
    i += 1
    return &a[i - 1]
}

function gbyte() -> byte {
    i += 1
    return 'a' + i - 1
}

function gint() -> byte {
    i += 1
    return i - 1
}

function x() -> (byte, byte) {
    i += 1
    return ('a' + i - 1, 'a' + i - 1)
}

function e1(c: Channel<byte>, expected: byte) -> Channel<byte> {
    if i != expected {
        println("e1: got", i, "expected", expected)
        panic("fail")
    }
    i += 1
    return c
}

export interface Empty {}

export interface I {
    function get() -> byte
}

export struct S1 {
    i: byte,
}

export function (p: S1).get() -> byte {
    return p.i
}

export struct S2 {
    i: byte,
}

function e2(p: Empty, expected: byte) -> Empty {
    if i != expected {
        println("e2: got", i, "expected", expected)
        panic("fail")
    }
    i += 1
    return p
}

function e3(p: &I, expected: byte) -> &I {
    if i != expected {
        println("e3: got", i, "expected", expected)
        panic("fail")
    }
    i += 1
    return p
}

function main() {
    for i_1 in 0..<a.length() {
        a[i_1] = ' '
    }
    (*f(), *f(), *f()) = (gbyte(), gbyte(), gbyte())
    (*f(), *f()) = x()
    let mutable m = ({byte: byte})::new()
    m[10] = 'A'
    let mutable p1: boolean = false
    let mutable p2: boolean = false
    (*f(), p1) = m[gint()]
    (*f(), p2) = m[gint()]
    a[11] += '0'
    if not p1 or p2 {
        println("bad map check", i, p1, p2)
        panic("fail")
    }
    m[13] = 'B'
    m.remove(gint())
    gbyte()
    {
        let (_, present) = m[13]
        if present {
            println("bad map removal")
            panic("fail")
        }
    }
    let c = Channel<byte>::new(1)
    c.send('C')
    (*f(), p1) = e1(c, 16).receive()
    c.close()
    (*f(), p2) = e1(c, 18).receive()
    a[17] += '0'
    if not p1 or p2 {
        println("bad chan check", i, p1, p2)
        panic("fail")
    }
    let s1 = S1 { i: 'D' }
    let s2 = S2 { i: 'E' }
    let mutable iv: I = nil
    (*e3(&iv, 19), p1) = try_as<I>(e2(s1, 20))
    (*e3(&iv, 21), p2) = try_as<I>(e2(s2, 22))
    if not p1 or p2 {
        println("bad interface check", i, p1, p2)
        panic("fail")
    }
    let s = a[0..<i] as string
    if s != "def   ii A 0   C 0     " {
        println("bad array results:", s)
        panic("fail")
    }
}
