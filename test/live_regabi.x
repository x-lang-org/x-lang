// errorcheckwithauto -0 -l -live -wb=0 -d=ssa/insert_resched_checks/off
//x:build (amd64 && goexperiment.regabiargs) || (arm64 && goexperiment.regabiargs)
// Copyright 2014 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// liveness tests with inlining disabled.
// see also live2.go.

// X 0.0.1 — test/live_regabi.x
module main

import runtime
import unsafe as _

extern function printnl()

//x:noescape
extern function printpointer(_: &&integer)

//x:noescape
extern function printintpointer(_: &integer)

//x:noescape
extern function printstringpointer(_: &string)

//x:noescape
extern function printstring(_: string)

//x:noescape
extern function printbytepointer(_: &byte)

extern function printint(_: integer)

function f1() {
    let mutable x: &integer = nil
    printpointer(&x)
    printpointer(&x)
}

function f2(b: boolean) {
    if b {
        printint(0)
        return
    }
    let mutable x: &integer = nil
    printpointer(&x)
    printpointer(&x)
}

function f3(b1: boolean, b2: boolean) {
    printint(0)
    if b1 == false {
        printint(0)
        return
    }
    if b2 {
        let mutable x: &integer = nil
        printpointer(&x)
        printpointer(&x)
    } else {
        let mutable y: &integer = nil
        printpointer(&y)
        printpointer(&y)
    }
    printint(0)
}

function f4(b1: boolean, b2: boolean) {
    if b2 {
        printint(0)
        return
    }
    let mutable z: &&integer = nil
    let mutable x = &integer::zero()
    *x = 42
    z = &x
    printint(**z)
    if b2 {
        printint(1)
        return
    }
    loop {
        printint(**z)
    }
}

function f5(b1: boolean) {
    let mutable z: &&integer = nil
    if b1 {
        let mutable x = &integer::zero()
        *x = 42
        z = &x
    } else {
        let mutable y = &integer::zero()
        *y = 54
        z = &y
    }
    printint(**z)
}

function f6() -> (string, string) {
    let mutable y: string = ""
    y = "hello"
    return ("", y)
}

function f7() -> string {
    let mutable x: string = ""
    _ = &x
    x = "hello"
    return x
}

function f8() -> (string, string) {
    return g8()
}

extern function g8() -> (string, string)

let mutable i9: any

function f9() -> boolean {
    g8()
    let x = i9
    let y = g18() as any
    i9 = y
    return x != y
}

function f10() -> string {
    panic(1)
}

let mutable c: Channel<&integer>

let mutable b: boolean

// this used to have a spurious "live at entry to f11a: ~r0"
function f11a() -> &integer {
    wait race {
        c.receive() => {
            return nil
        }
        c.receive() => {
            return nil
        }
    }
}

function f11b() -> &integer {
    let p = &integer::zero()
    if b {
        printint(1)
        wait race {
            c.receive() => {
                return nil
            }
            c.receive() => {
                return nil
            }
        }
    }
    println(*p)
    return nil
}

let mutable sink: &integer

function f11c() -> &integer {
    let p = &integer::zero()
    sink = p
    if b {
        printint(1)
        wait race {
            c.receive() => {
            }
            c.receive() => {
            }
        }
    }
    println(*p)
    return nil
}

function f12() -> &integer {
    if b {
        wait race {
        }
    } else {
        return nil
    }
}

function f13() {
    let mutable s = g14()
    s = h13(s, g13(s))
}

extern function g13(_: string) -> string

extern function h13(_: string, _: string) -> string

function f14() {
    let mutable x = g14()
    printstringpointer(&x)
}

extern function g14() -> string

let mutable m: {string: integer}

let mutable mi: {any: integer}

// str and iface are used to ensure that a temp is required for runtime calls below.
extern function str() -> string

extern function iface() -> any

function f16() {
    if b {
        mi.remove(iface())
    }
    mi.remove(iface())
    mi.remove(iface())
}

let mutable m2s: {string: &byte}

let mutable m2: {[string; 2]: &byte}

let mutable x2: [string; 2]

let mutable bp: &byte

function f17a(p: &byte) {
    if b {
        m2[x2] = p
    }
    m2[x2] = p
    m2[x2] = p
}

function f17b(p: &byte) {
    if b {
        m2s[str()] = p
    }
    m2s[str()] = p
    m2s[str()] = p
}

function f17c() {
    if b {
        m2s[str()] = f17d()
    }
    m2s[str()] = f17d()
    m2s[str()] = f17d()
}

extern function f17d() -> &byte

extern function g18() -> [string; 2]

function f18() {
    let mutable z: &byte = nil
    if b {
        z = m2[g18()]
    }
    z = m2[g18()]
    z = m2[g18()]
    printbytepointer(z)
}

let mutable ch: Channel<&byte>

// byteptr is used to ensure that a temp is required for runtime calls below.
extern function byteptr() -> &byte

function f19() {
    let mutable z: &byte = nil
    if b {
        z = ch.receive()
    }
    z = ch.receive()
    z = ch.receive()
    printbytepointer(z)
}

function f20() {
    if b {
        ch.send(byteptr())
    }
    ch.send(byteptr())
    ch.send(byteptr())
}

function f21(x: string, y: string) {
    let mutable z: &byte = nil
    if b {
        z = m2[([string; 2]) { x, y }]
    }
    z = m2[([string; 2]) { "x", "y" }]
    z = m2[([string; 2]) { "x", "y" }]
    printbytepointer(z)
}

function f21b() {
    let mutable z: &byte = nil
    if b {
        z = m2[([string; 2]) { "x", "y" }]
    }
    z = m2[([string; 2]) { "x", "y" }]
    z = m2[([string; 2]) { "x", "y" }]
    printbytepointer(z)
}

function f23(x: string, y: string) {
    let mutable z: &byte = nil
    let mutable ok: boolean = false
    if b {
        (z, ok) = m2[([string; 2]) { x, y }]
    }
    (z, ok) = m2[([string; 2]) { "x", "y" }]
    (z, ok) = m2[([string; 2]) { "x", "y" }]
    printbytepointer(z)
    print(ok)
}

function f23b() {
    let mutable z: &byte = nil
    let mutable ok: boolean = false
    if b {
        (z, ok) = m2[([string; 2]) { "x", "y" }]
    }
    (z, ok) = m2[([string; 2]) { "x", "y" }]
    (z, ok) = m2[([string; 2]) { "x", "y" }]
    printbytepointer(z)
    print(ok)
}

function f24(x: string, y: string) {
    if b {
        m2[([string; 2]) { x, y }] = nil
    }
    m2[([string; 2]) { "x", "y" }] = nil
    m2[([string; 2]) { "x", "y" }] = nil
}

function f24b() {
    if b {
        m2[([string; 2]) { "x", "y" }] = nil
    }
    m2[([string; 2]) { "x", "y" }] = nil
    m2[([string; 2]) { "x", "y" }] = nil
}

// Non-open-coded defers should not cause autotmps.  (Open-coded defers do create extra autotmps).
function f25(b: boolean) {
    {
        let mutable i = 0
        while i < 2 {
            defer g25()
            i += 1
        }
    }
    if b {
        return
    }
    let mutable x: string = ""
    x = g14()
    printstring(x)
    return
}

extern function g25()

function f26(b: boolean) {
    if b {
        print26(nil as &integer, nil as &integer, nil as &integer)
    }
    print26(nil as &integer, nil as &integer, nil as &integer)
    print26(nil as &integer, nil as &integer, nil as &integer)
    printnl()
}

//x:noescape
extern function print26(_: [any]...)

function f27(b: boolean) {
    let mutable x = 0
    if b {
        call27(function() {
            x += 1
        })
    }
    call27(function() {
        x += 1
    })
    call27(function() {
        x += 1
    })
    printnl()
}

function f27defer(b: boolean) {
    let mutable x = 0
    if b {
        defer call27(function() {
            x += 1
        })
    }
    defer call27(function() {
        x += 1
    })
    printnl()
    return
}

function f27go(b: boolean) {
    let mutable x = 0
    if b {
        concurrently { call27(function() {
            x += 1
        }) }
    }
    concurrently { call27(function() {
        x += 1
    }) }
    printnl()
}

//x:noescape
extern function call27(_: () -> unit)

let mutable s1: string

let mutable s2: string

let mutable s3: string

let mutable s4: string

let mutable s5: string

let mutable s6: string

let mutable s7: string

let mutable s8: string

let mutable s9: string

let mutable s10: string

function f28(b: boolean) {
    if b {
        printstring(s1 + s2 + s3 + s4 + s5 + s6 + s7 + s8 + s9 + s10)
    }
    printstring(s1 + s2 + s3 + s4 + s5 + s6 + s7 + s8 + s9 + s10)
    printstring(s1 + s2 + s3 + s4 + s5 + s6 + s7 + s8 + s9 + s10)
}

function f29(b: boolean) {
    if b {
        for k in m.keys() {
            printstring(k)
        }
    }
    for k in m.keys() {
        printstring(k)
    }
    for k in m.keys() {
        printstring(k)
    }
}

// copy of array of pointers should die at end of range loop
let mutable pstructarr: [Pstruct; 10]

// Struct size chosen to make pointer to element in pstructarr
// not computable by strength reduction.
struct Pstruct {
    intp: &integer,
    _pad0: [byte; 8],
}

function f30(b: boolean) {
    if b {
        for p in pstructarr {
            printintpointer(p.intp)
        }
    }
    for p in pstructarr {
        printintpointer(p.intp)
    }
    for p in pstructarr {
        printintpointer(p.intp)
    }
}

function f31(b1: boolean, b2: boolean, b3: boolean) {
    if b1 {
        g31(g18())
    }
    if b2 {
        h31(g18())
    }
    if b3 {
        panic(g18())
    }
    print(b3)
}

extern function g31(_: any)

extern function h31(_: [any]...)

export type T32 = integer

export function (mutable t: &T32).inc() {
    *t += 1
}

let mutable t32: T32

function f32(b: boolean) {
    if b {
        call32(t32.inc)
    }
    call32(t32.inc)
    call32(t32.inc)
}

//x:noescape
extern function call32(_: () -> unit)

let mutable m33: {any: integer}

function f33() {
    if m33[byteptr()] == 0 {
        printnl()
        return
    } else {
        printnl()
    }
    printnl()
}

function f34() {
    if m33[byteptr()] == 0 {
        printnl()
        return
    }
    printnl()
}

function f35() {
    if m33[byteptr()] == 0 and m33[byteptr()] == 0 {
        printnl()
        return
    }
    printnl()
}

function f36() {
    if m33[byteptr()] == 0 or m33[byteptr()] == 0 {
        printnl()
        return
    }
    printnl()
}

function f37() {
    if (m33[byteptr()] == 0 or m33[byteptr()] == 0) and m33[byteptr()] == 0 {
        printnl()
        return
    }
    printnl()
}

let mutable c38: Channel<string>

extern function fc38() -> Channel<string>

extern function fi38(_: integer) -> &string

extern function fb38() -> &boolean

function f38(b: boolean) {
    if b {
        wait race {
            fc38().receive() => {
                printnl()
            }
            fc38().send(*fi38(1)) => {
                printnl()
            }
            *fi38(2) = fc38().receive() => {
                printnl()
            }
            (*fi38(3), *fb38()) = fc38().receive() => {
                printnl()
            }
        }
        printnl()
    }
    printnl()
}

function f39() -> [integer] {
    let mutable x: [integer] = nil
    x = [1]
    printnl()
    return x
}

function f39a() -> [integer] {
    let mutable x: [integer] = nil
    x = [1]
    printnl()
    return x
}

function f39b() -> [&integer; 10] {
    let mutable x: [&integer; 10] = ([&integer; 10])::zero()
    x = ([&integer; 10])::zero()
    x[0] = &integer::zero()
    printnl()
    return x
}

function f39c() -> [&integer; 10] {
    let mutable x: [&integer; 10] = ([&integer; 10])::zero()
    x = ([&integer; 10])::zero()
    x[0] = &integer::zero()
    printnl()
    return x
}

export struct T40 {
    m: {integer: integer},
}

//x:linkname use_t40 main.useT40
//x:noescape
extern function use_t40(_: &T40)

//x:linkname new_t40 main.newT40
function new_t40() -> &T40 {
    let mutable ret = T40 {}
    ret.m = ({integer: integer})::with_capacity(42)
    return &ret
}

function good40() {
    let mutable ret = T40 {}
    ret.m = ({integer: integer})::new()
    let t = &ret
    printnl()
    use_t40(t)
}

function bad40() {
    let t = new_t40()
    _ = t
    printnl()
}

function ddd1(x: &integer, y: &integer) {
    ddd2(x, y)
    printnl()
}

function ddd2(a: [&integer]...) {
    sink = a[0]
}

// issue 16016: autogenerated wrapper should have arguments live
export struct T {}

export function (&T).foo(ptr: &integer) {
}

export struct R {
    export t: &T,
}

export function (self_recv: R).foo(ptr: &integer) {
    self_recv.t.foo(ptr)
}

// issue 18860: output arguments must be live all the time if there is a defer.
// In particular, at printint r must be live.
function f41(p: &integer, q: &integer) -> &integer {
    let mutable r: &integer = nil
    r = p
    defer function() {
        recover()
    }()
    printint(0)
    r = q
    return r
}

function f42() {
    let mutable p: integer = 0
    let mutable q: integer = 0
    let mutable r: integer = 0
    f43([&p, &q, &r])
    f43([&p, &r, &q])
    f43([&q, &p, &r])
}

//x:noescape
extern function f43(a: [&integer])

// Assigning to a sub-element that makes up an entire local variable
// should clobber that variable.
function f44(f: () -> [&integer; 2]) -> any {
    struct T {
        s: [[&integer; 2]; 1],
    }
    let mutable ret = T {}
    ret.s[0] = f()
    return ret
}

function f45(a: &byte, b: &byte, c: &byte, d: &byte, e: &byte, f: &byte, g: &byte, h: &byte, i: &byte, j: &byte, k: &byte, l: &byte) {
    f46(a, b, c, d, e, f, g, h, i, j, k, l)
    runtime::keep_alive(a)
    runtime::keep_alive(b)
    runtime::keep_alive(c)
    runtime::keep_alive(d)
    runtime::keep_alive(e)
    runtime::keep_alive(f)
    runtime::keep_alive(g)
    runtime::keep_alive(h)
    runtime::keep_alive(i)
    runtime::keep_alive(j)
    runtime::keep_alive(k)
    runtime::keep_alive(l)
}

//x:noinline
function f46(a: &byte, b: &byte, c: &byte, d: &byte, e: &byte, f: &byte, g: &byte, h: &byte, i: &byte, j: &byte, k: &byte, l: &byte) {
}
