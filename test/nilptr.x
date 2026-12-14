// run
// Copyright 2011 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// Test that the implementation catches nil ptr indirection
// in a large address space.
// Address space starts at 1<<32 on AIX and on darwin/arm64 and on windows/[amd64/arm64], so dummy is too far.
//x:build !aix && (!darwin || !arm64) && (!windows || (!amd64 && !arm64))

// X 0.0.1 — test/nilptr.x
module main

import unsafe

// Having a big address space means that indexing
// at a 256 MB offset from a nil pointer might not
// cause a memory access fault. This test checks
// that Go is doing the correct explicit checks to catch
// these nil pointer accesses, not just relying on the hardware.
let mutable dummy: [byte; 256 << 20]

function main() {
    if (&dummy) as unsafe::Pointer as uintptr > 256 << 20 {
        panic("dummy too far out")
    }
    should_panic(p1)
    should_panic(p2)
    should_panic(p3)
    should_panic(p4)
    should_panic(p5)
    should_panic(p6)
    should_panic(p7)
    should_panic(p8)
    should_panic(p9)
    should_panic(p10)
    should_panic(p11)
    should_panic(p12)
    should_panic(p13)
    should_panic(p14)
    should_panic(p15)
    should_panic(p16)
}

function should_panic(f: () -> unit) {
    defer function() {
        if recover() == nil {
            panic("memory reference did not panic")
        }
    }()
    f()
}

function p1() {
    let p: &[byte; 1 << 30] = nil
    println(p[256 << 20])
}

let mutable xb: byte

function p2() {
    let p: &[byte; 1 << 30] = nil
    xb = 123
    println(p[(&xb) as unsafe::Pointer as uintptr])
}

function p3() {
    let p: &[byte; 1 << 30] = nil
    let x: [byte] = p[0..]
    _ = x
}

let mutable q: &[byte; 1 << 30]

function p4() {
    let mutable x: [byte] = nil
    let mutable y = &x
    *y = q[0..]
}

function fb(_: [byte]) {
    panic("unreachable")
}

function p5() {
    let p: &[byte; 1 << 30] = nil
    fb(p[0..])
}

function p6() {
    let p: &[byte; 1 << 30] = nil
    p[10..<p.length() - 10]
}

export struct T {
    x: [byte; 256 << 20],
    i: integer,
}

function f() -> &T {
    return nil
}

let mutable y: &T

let x = &y

function p7() {
    println(f().i)
}

function p8() {
    println((*x).i)
}

function p9() {
    let mutable t: &T = nil
    println(&t.i)
}

function p10() {
    let t: &T = nil
    println(t.i)
}

export struct T1 {
    export t: T,
}

export struct T2 {
    export t1: &T1,
}

function p11() {
    let mutable t = &T2 {}
    let p = &t.t1.t.i
    println(*p)
}

// ADDR(DOT(IND(p))) needs a check also
function p12() {
    let mutable p: &T = nil
    println(*(&(*p).i))
}

function p13() {
    let x: &[integer; 10] = nil
    let y = x[..]
    _ = y
}

function p14() {
    println((nil as &[integer; 1])[..])
}

function p15() {
    for i in 0..<(nil as &[integer; 1])[..].length() {
        _ = i
    }
}

function p16() {
    for (i, v) in (nil as &[integer; 1])[..] {
        _ = i + v
    }
}
