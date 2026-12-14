// run
// Copyright 2009 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// Test arrays and slices.

// X 0.0.1 — test/ken/array.x
module main

function setpd(mutable a: [integer]) {
    {
        let mutable i = 0
        while i < a.length() {
            a[i] = i
            i += 1
        }
    }
}

function sumpd(a: [integer]) -> integer {
    let mutable t = 0
    {
        let mutable i = 0
        while i < a.length() {
            t += a[i]
            i += 1
        }
    }
    return t
}

function setpf(mutable a: &[integer; 20]) {
    {
        let mutable i = 0
        while i < a.length() {
            a[i] = i
            i += 1
        }
    }
}

function sumpf(a: &[integer; 20]) -> integer {
    let mutable t = 0
    {
        let mutable i = 0
        while i < a.length() {
            t += a[i]
            i += 1
        }
    }
    return t
}

function res(t: integer, lb: integer, hb: integer) {
    let sb = (hb - lb) * (hb + lb - 1) / 2
    if t != sb {
        print("lb=", lb, "; hb=", hb, "; t=", t, "; sb=", sb, "\n")
        panic("res")
    }
}

// call ptr dynamic with ptr dynamic
function testpdpd() {
    let mutable a = ([integer])::with_length_and_capacity(10, 100)
    if a.length() != 10 and a.capacity() != 100 {
        print("len and cap from new: ", a.length(), " ", a.capacity(), "\n")
        panic("fail")
    }
    a = a[0..<100]
    setpd(a)
    a = a[0..<10]
    res(sumpd(a), 0, 10)
    a = a[5..<25]
    res(sumpd(a), 5, 25)
    a = a[30..<95]
    res(sumpd(a), 35, 100)
}

// call ptr fixed with ptr fixed
function testpfpf() {
    let mutable a: [integer; 20] = ([integer; 20])::zero()
    setpf(&a)
    res(sumpf(&a), 0, 20)
}

// call ptr dynamic with ptr fixed from new
function testpdpf1() {
    let a = &([integer; 40])::zero()
    setpd(a[0..])
    res(sumpd(a[0..]), 0, 40)
    let b = (*a)[5..<30]
    res(sumpd(b), 5, 30)
}

// call ptr dynamic with ptr fixed from var
function testpdpf2() {
    let a: [integer; 80] = ([integer; 80])::zero()
    setpd(a[0..])
    res(sumpd(a[0..]), 0, 80)
}

// generate bounds error with ptr dynamic
function testpdfault() {
    let mutable a = ([integer])::with_length(100)
    print("good\n")
    {
        let mutable i = 0
        while i < 100 {
            a[i] = 0
            i += 1
        }
    }
    print("should fault\n")
    a[100] = 0
    print("bad\n")
}

// generate bounds error with ptr fixed
function testfdfault() {
    let mutable a: [integer; 80] = ([integer; 80])::zero()
    print("good\n")
    {
        let mutable i = 0
        while i < 80 {
            a[i] = 0
            i += 1
        }
    }
    print("should fault\n")
    let x = 80
    a[x] = 0
    print("bad\n")
}

function main() {
    testpdpd()
    testpfpf()
    testpdpf1()
    testpdpf2()
}
