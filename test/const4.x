// run
// Copyright 2011 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// Test len constants and non-constants, https://golang.org/issue/3244.

// X 0.0.1 — test/const4.x
module main

let mutable b: struct { a: [integer; 10] }

let mutable m: {string: [integer; 20]}

let mutable s: [[integer; 30]]

const N1 = b.a.length()

const N2 = m[""].length()

const N3 = s[10].length()

let n4 = f().length()

let n5 = (c.receive()).length()

let n6 = g().capacity()

let n7 = (c1.receive()).capacity()

let called_f = false

function f() -> &[integer; 40] {
    called_f = true
    return nil
}

let c = function() -> Channel<&[integer; 50]> {
    let c = Channel<&[integer; 50]>::new(2)
    c.send(nil)
    c.send(&([integer; 50])::zero())
    return c
}()

let called_g = false

function g() -> &[integer; 60] {
    called_g = true
    return nil
}

let c1 = function() -> Channel<&[integer; 70]> {
    let c = Channel<&[integer; 70]>::new(2)
    c.send(nil)
    c.send(&([integer; 70])::zero())
    return c
}()

function main() {
    if N1 != 10 or N2 != 20 or N3 != 30 or n4 != 40 or n5 != 50 or n6 != 60 or n7 != 70 {
        println("BUG:", N1, N2, N3, n4, n5, n6, n7)
        panic("fail")
    }
    if not called_f {
        println("BUG: did not call f")
        panic("fail")
    }
    if c.receive() == nil {
        println("BUG: did not receive from c")
        panic("fail")
    }
    if not called_g {
        println("BUG: did not call g")
        panic("fail")
    }
    if c1.receive() == nil {
        println("BUG: did not receive from c1")
        panic("fail")
    }
}
