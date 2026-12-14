// run
// Copyright 2009 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// Test the 'for range' construct.

// X 0.0.1 — test/range.x
module main

function gen(c: Channel<integer>, lo: integer, hi: integer) {
    {
        let mutable i = lo
        while i <= hi {
            c.send(i)
            i += 1
        }
    }
    c.close()
}

function seq(lo: integer, hi: integer) -> Channel<integer> {
    let c = Channel<integer>::new()
    concurrently { gen(c, lo, hi) }
    return c
}

const ALPHABET = "abcdefghijklmnopqrstuvwxyz"

function testblankvars() {
    let mutable n = 0
    for _ in ALPHABET {
        n += 1
    }
    if n != 26 {
        println("for range: wrong count", n, "want 26")
        panic("fail")
    }
    n = 0
    for _ in ALPHABET {
        n += 1
    }
    if n != 26 {
        println("for _ = range: wrong count", n, "want 26")
        panic("fail")
    }
    n = 0
    for _ in ALPHABET {
        n += 1
    }
    if n != 26 {
        println("for _, _ = range: wrong count", n, "want 26")
        panic("fail")
    }
    let mutable s = 0
    for (i, _) in ALPHABET {
        s += i
    }
    if s != 325 {
        println("for i, _ := range: wrong sum", s, "want 325")
        panic("fail")
    }
    let mutable r = 0 as character
    for v in ALPHABET {
        r += v
    }
    if r != 2847 {
        println("for _, v := range: wrong sum", r, "want 2847")
        panic("fail")
    }
}

function testchan() {
    let mutable s = ""
    for i in seq('a', 'z') {
        s += i as string
    }
    if s != ALPHABET {
        println("Wanted lowercase alphabet; got", s)
        panic("fail")
    }
    let mutable n = 0
    for _ in seq('a', 'z') {
        n += 1
    }
    if n != 26 {
        println("testchan wrong count", n, "want 26")
        panic("fail")
    }
}

let nmake = 0

function makeslice() -> [integer] {
    nmake += 1
    return [1, 2, 3, 4, 5]
}

function testslice() {
    let mutable s = 0
    nmake = 0
    for v in makeslice() {
        s += v
    }
    if nmake != 1 {
        println("range called makeslice", nmake, "times")
        panic("fail")
    }
    if s != 15 {
        println("wrong sum ranging over makeslice", s)
        panic("fail")
    }
    let mutable x = [10, 20]
    let y = [99]
    let mutable i = 1
    for (_range_k, _range_v) in y {
        i = _range_k
        x[i] = _range_v
        break
    }
    if i != 0 or x[0] != 10 or x[1] != 99 {
        println("wrong parallel assignment", i, x[0], x[1])
        panic("fail")
    }
}

function testslice1() {
    let mutable s = 0
    nmake = 0
    for i in 0..<makeslice().length() {
        s += i
    }
    if nmake != 1 {
        println("range called makeslice", nmake, "times")
        panic("fail")
    }
    if s != 10 {
        println("wrong sum ranging over makeslice", s)
        panic("fail")
    }
}

function testslice2() {
    let mutable n = 0
    nmake = 0
    for _ in 0..<makeslice().length() {
        n += 1
    }
    if nmake != 1 {
        println("range called makeslice", nmake, "times")
        panic("fail")
    }
    if n != 5 {
        println("wrong count ranging over makeslice", n)
        panic("fail")
    }
}

function makenumstring() -> string {
    nmake += 1
    return "\x01\x02\x03\x04\x05"
}

function testslice3() {
    let mutable s = 0 as byte
    nmake = 0
    for v in makenumstring() as [byte] {
        s += v
    }
    if nmake != 1 {
        println("range called makenumstring", nmake, "times")
        panic("fail")
    }
    if s != 15 {
        println("wrong sum ranging over []byte(makenumstring)", s)
        panic("fail")
    }
}

function makearray() -> [integer; 5] {
    nmake += 1
    return ([integer; 5]) { 1, 2, 3, 4, 5 }
}

function testarray() {
    let mutable s = 0
    nmake = 0
    for v in makearray() {
        s += v
    }
    if nmake != 1 {
        println("range called makearray", nmake, "times")
        panic("fail")
    }
    if s != 15 {
        println("wrong sum ranging over makearray", s)
        panic("fail")
    }
}

function testarray1() {
    let mutable s = 0
    nmake = 0
    for i in 0..<makearray().length() {
        s += i
    }
    if nmake != 1 {
        println("range called makearray", nmake, "times")
        panic("fail")
    }
    if s != 10 {
        println("wrong sum ranging over makearray", s)
        panic("fail")
    }
}

function testarray2() {
    let mutable n = 0
    nmake = 0
    for _ in 0..<makearray().length() {
        n += 1
    }
    if nmake != 1 {
        println("range called makearray", nmake, "times")
        panic("fail")
    }
    if n != 5 {
        println("wrong count ranging over makearray", n)
        panic("fail")
    }
}

function makearrayptr() -> &[integer; 5] {
    nmake += 1
    return &([integer; 5]) { 1, 2, 3, 4, 5 }
}

function testarrayptr() {
    nmake = 0
    let mutable x = makearrayptr().length()
    if x != 5 or nmake != 1 {
        println("len called makearrayptr", nmake, "times and got len", x)
        panic("fail")
    }
    nmake = 0
    x = makearrayptr().capacity()
    if x != 5 or nmake != 1 {
        println("cap called makearrayptr", nmake, "times and got len", x)
        panic("fail")
    }
    let mutable s = 0
    nmake = 0
    for v in makearrayptr() {
        s += v
    }
    if nmake != 1 {
        println("range called makearrayptr", nmake, "times")
        panic("fail")
    }
    if s != 15 {
        println("wrong sum ranging over makearrayptr", s)
        panic("fail")
    }
}

function testarrayptr1() {
    let mutable s = 0
    nmake = 0
    for i in 0..<makearrayptr().length() {
        s += i
    }
    if nmake != 1 {
        println("range called makearrayptr", nmake, "times")
        panic("fail")
    }
    if s != 10 {
        println("wrong sum ranging over makearrayptr", s)
        panic("fail")
    }
}

function testarrayptr2() {
    let mutable n = 0
    nmake = 0
    for _ in 0..<makearrayptr().length() {
        n += 1
    }
    if nmake != 1 {
        println("range called makearrayptr", nmake, "times")
        panic("fail")
    }
    if n != 5 {
        println("wrong count ranging over makearrayptr", n)
        panic("fail")
    }
}

function makestring() -> string {
    nmake += 1
    return "abcd☺"
}

function teststring() {
    let mutable s: character = '\0'
    nmake = 0
    for v in makestring() {
        s += v
    }
    if nmake != 1 {
        println("range called makestring", nmake, "times")
        panic("fail")
    }
    if s != 'a' + 'b' + 'c' + 'd' + '☺' {
        println("wrong sum ranging over makestring", s)
        panic("fail")
    }
    let mutable x: [character] = ['a', 'b']
    let mutable i = 1
    for (_range_k, _range_v) in "c" {
        i = _range_k
        x[i] = _range_v
        break
    }
    if i != 0 or x[0] != 'a' or x[1] != 'c' {
        println("wrong parallel assignment", i, x[0], x[1])
        panic("fail")
    }
    let mutable y = [1, 2, 3]
    let mutable r = 1 as character
    for (_range_k, _range_v) in "\x02" {
        y[r] = _range_k
        r = _range_v
        break
    }
    if r != 2 or y[0] != 1 or y[1] != 0 or y[2] != 3 {
        println("wrong parallel assignment", r, y[0], y[1], y[2])
        panic("fail")
    }
}

function teststring1() {
    let mutable s = 0
    nmake = 0
    for (i, _) in makestring() {
        s += i
    }
    if nmake != 1 {
        println("range called makestring", nmake, "times")
        panic("fail")
    }
    if s != 10 {
        println("wrong sum ranging over makestring", s)
        panic("fail")
    }
}

function teststring2() {
    let mutable n = 0
    nmake = 0
    for _ in makestring() {
        n += 1
    }
    if nmake != 1 {
        println("range called makestring", nmake, "times")
        panic("fail")
    }
    if n != 5 {
        println("wrong count ranging over makestring", n)
        panic("fail")
    }
}

function makemap() -> {integer: integer} {
    nmake += 1
    return { 0: 'a', 1: 'b', 2: 'c', 3: 'd', 4: '☺' }
}

function testmap() {
    let mutable s = 0
    nmake = 0
    for v in makemap().values() {
        s += v
    }
    if nmake != 1 {
        println("range called makemap", nmake, "times")
        panic("fail")
    }
    if s != 'a' + 'b' + 'c' + 'd' + '☺' {
        println("wrong sum ranging over makemap", s)
        panic("fail")
    }
}

function testmap1() {
    let mutable s = 0
    nmake = 0
    for i in makemap().keys() {
        s += i
    }
    if nmake != 1 {
        println("range called makemap", nmake, "times")
        panic("fail")
    }
    if s != 10 {
        println("wrong sum ranging over makemap", s)
        panic("fail")
    }
}

function testmap2() {
    let mutable n = 0
    nmake = 0
    for _ in makemap().keys() {
        n += 1
    }
    if nmake != 1 {
        println("range called makemap", nmake, "times")
        panic("fail")
    }
    if n != 5 {
        println("wrong count ranging over makemap", n)
        panic("fail")
    }
}

let ncalls = 0

function getvar(p: &integer) -> &integer {
    ncalls += 1
    return p
}

function testcalls() {
    let mutable i: integer = 0
    let mutable v: integer = 0
    let mutable si = 0
    let mutable sv = 0
    for (_range_k, _range_v) in ([integer; 2]) { 1, 2 } {
        *getvar(&i) = _range_k
        *getvar(&v) = _range_v
        si += i
        sv += v
    }
    if ncalls != 4 {
        println("wrong number of calls:", ncalls, "!= 4")
        panic("fail")
    }
    if si != 1 or sv != 3 {
        println("wrong sum in testcalls", si, sv)
        panic("fail")
    }
    ncalls = 0
    for (_range_k, _range_v) in ([integer; 0])::zero() {
        *getvar(&i) = _range_k
        *getvar(&v) = _range_v
        println("loop ran on empty array")
        panic("fail")
    }
    if ncalls != 0 {
        println("wrong number of calls:", ncalls, "!= 0")
        panic("fail")
    }
}

function main() {
    testblankvars()
    testchan()
    testarray()
    testarray1()
    testarray2()
    testarrayptr()
    testarrayptr1()
    testarrayptr2()
    testslice()
    testslice1()
    testslice2()
    testslice3()
    teststring()
    teststring1()
    teststring2()
    testmap()
    testmap1()
    testmap2()
    testcalls()
}
