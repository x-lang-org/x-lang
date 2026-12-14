// run
// Copyright 2009 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// Test composite literals.

// X 0.0.1 — test/complit.x
module main

export struct T {
    i: integer,
    f: float,
    s: string,
    next: &T,
}

export struct R {
    num: integer,
}

function itor(a: integer) -> &R {
    let mutable r = &R {}
    r.num = a
    return r
}

function eq(a: [&R]) {
    {
        let mutable i = 0
        while i < a.length() {
            if a[i].num != i {
                panic("bad")
            }
            i += 1
        }
    }
}

function teq(mutable t: &T, n: integer) {
    {
        let mutable i = 0
        while i < n {
            if t == nil or t.i != i {
                panic("bad")
            }
            t = t.next
            i += 1
        }
    }
    if t != nil {
        panic("bad")
    }
}

export struct P {
    a: integer,
    b: integer,
}

export function new_p(a: integer, b: integer) -> &P {
    return &P { a: a, b: b }
}

function main() {
    let mutable t = T {}
    t = T { i: 0, f: 7.2, s: "hi", next: &t }
    let mutable tp: &T = nil
    tp = &T { i: 0, f: 7.2, s: "hi", next: &t }
    let tl = &T { i: 0, next: &T { i: 1, next: &T { i: 2, next: &T { i: 3, next: &T { i: 4 } } } } }
    teq(tl, 5)
    let a1 = [1, 2, 3]
    if a1.length() != 3 {
        panic("a1")
    }
    let a2 = ([integer; 10]) { 1, 2, 3 }
    if a2.length() != 10 or a2.capacity() != 10 {
        panic("a2")
    }
    let a3 = ([integer; 10]) { 1, 2, 3 }
    if a3.length() != 10 or a2[3] != 0 {
        panic("a3")
    }
    let mutable oai: [integer] = nil
    oai = [1, 2, 3]
    if oai.length() != 3 {
        panic("oai")
    }
    let at = ([&T; 3]) { &t, tp, &t }
    if at.length() != 3 {
        panic("at")
    }
    let c = Channel<integer>::new()
    let ac: [Channel<integer>] = [c, c, c]
    if ac.length() != 3 {
        panic("ac")
    }
    let aat: [[&T; at.length()]] = [at, at]
    if aat.length() != 2 or aat[1].length() != 3 {
        panic("aat")
    }
    let s = ['h', 'e', 'l', 'l', 'o'] as string
    if s != "hello" {
        panic("s")
    }
    let m = { "one": 1.0, "two": 2.0, "pi": 22. / 7. }
    if m.length() != 3 {
        panic("m")
    }
    eq([itor(0), itor(1), itor(2), itor(3), itor(4), itor(5)])
    eq([&R { num: 0 }, &R { num: 1 }, &R { num: 2 }, &R { num: 3 }, &R { num: 4 }, &R { num: 5 }])
    let p1 = new_p(1, 2)
    let p2 = new_p(1, 2)
    if p1 == p2 {
        panic("NewP")
    }
}
