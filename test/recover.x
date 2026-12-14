// run
// Copyright 2010 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// Test of basic recover functionality.

// X 0.0.1 — test/recover.x
module main

import os
import reflect
import runtime

function main() {
    let interp = os::getenv("GOSSAINTERP") != ""
    test1()
    test1_with_closures()
    test2()
    test3()
    if not interp {
        test4()
    }
    test5()
    test6()
    test6_with_closures()
    test7()
    test8()
    test9()
    if not interp {
        test9reflect1()
        test9reflect2()
    }
    test10()
    if not interp {
        test10reflect1()
        test10reflect2()
    }
    test11()
    if not interp {
        test11reflect1()
        test11reflect2()
    }
    test111()
    test12()
    if not interp {
        test12reflect1()
        test12reflect2()
    }
    test13()
    if not interp {
        test13reflect1()
        test13reflect2()
    }
    test14()
    if not interp {
        test14reflect1()
        test14reflect2()
        test15()
        test16()
    }
}

function die() {
    runtime::breakpoint()
}

function must_recover_body(v1: any, v2: any, v3: any, x: any) {
    let mutable v = v1
    if v != nil {
        println("spurious recover", v)
        die()
    }
    v = v2
    if v == nil {
        println("missing recover", assert_as<integer>(x))
        die()
    }
    if v != x {
        println("wrong value", v, x)
        die()
    }
    v = v3
    if v != nil {
        println("recover didn't recover")
        die()
    }
}

function double_recover() -> any {
    return recover()
}

function must_recover(x: any) {
    must_recover_body(double_recover(), recover(), recover(), x)
}

function must_not_recover() {
    let v = recover()
    if v != nil {
        println("spurious recover", v)
        die()
    }
}

function without_recover() {
    must_not_recover()
}

function without_recover_recursive(n: integer) {
    if n == 0 {
        without_recover_recursive(1)
    } else {
        let v = recover()
        if v != nil {
            println("spurious recover (recursive)", v)
            die()
        }
    }
}

function test1() {
    defer must_not_recover()
    defer must_recover(1)
    defer without_recover()
    defer without_recover_recursive(0)
    panic(1)
}

// Repeat test1 with closures instead of standard function.
// Interesting because recover bases its decision
// on the frame pointer of its caller, and a closure's
// frame pointer is in the middle of its actual arguments
// (after the hidden ones for the closed-over variables).
function test1_with_closures() {
    defer function() {
        let v = recover()
        if v != nil {
            println("spurious recover in closure")
            die()
        }
    }()
    defer function(x: any) {
        must_not_recover()
        let v = recover()
        if v == nil {
            println("missing recover", assert_as<integer>(x))
            die()
        }
        if v != x {
            println("wrong value", v, x)
            die()
        }
    }(1)
    defer function() {
        must_not_recover()
    }()
    panic(1)
}

function test2() {
    defer must_recover(2)
    defer recover()
    panic(2)
}

function test3() {
    defer must_not_recover()
    defer function() {
        recover()
    }()
    panic(3)
}

function test4() {
    defer must_not_recover()
    defer function() {
        defer recover()
    }()
    panic(4)
}

// Check that closures can set output arguments.
// Run g().  If it panics, return x; else return deflt.
function try(g: () -> unit, deflt: any) -> any {
    let mutable x: any = nil
    _ = x
    defer function() {
        {
            let v = recover()
            if v != nil {
                x = v
            }
        }
    }()
    defer g()
    return deflt
}

// Check that closures can set output arguments.
// Run g().  If it panics, return x; else return deflt.
function try1(g: () -> unit, deflt: any) -> any {
    let mutable x: any = nil
    defer function() {
        {
            let v = recover()
            if v != nil {
                x = v
            }
        }
    }()
    defer g()
    x = deflt
    return x
}

function test5() {
    let mutable v = assert_as<integer>(try(function() {
        panic(5)
    }, 55))
    if v != 5 {
        println("wrong value", v, 5)
        die()
    }
    let mutable s = assert_as<string>(try(function() {
    }, "hi"))
    if s != "hi" {
        println("wrong value", s, "hi")
        die()
    }
    v = assert_as<integer>(try1(function() {
        panic(5)
    }, 55))
    if v != 5 {
        println("try1 wrong value", v, 5)
        die()
    }
    s = assert_as<string>(try1(function() {
    }, "hi"))
    if s != "hi" {
        println("try1 wrong value", s, "hi")
        die()
    }
}

// When a deferred big call starts, it must first
// create yet another stack segment to hold the
// giant frame for x.  Make sure that doesn't
// confuse recover.
function big(must_recover: boolean) {
    let mutable x: [integer; 100000] = ([integer; 100000])::zero()
    x[0] = 1
    x[99999] = 1
    _ = x
    let v = recover()
    if must_recover {
        if v == nil {
            println("missing big recover")
            die()
        }
    } else {
        if v != nil {
            println("spurious big recover")
            die()
        }
    }
}

function test6() {
    defer big(false)
    defer big(true)
    panic(6)
}

function test6_with_closures() {
    defer function() {
        let mutable x: [integer; 100000] = ([integer; 100000])::zero()
        x[0] = 1
        x[99999] = 1
        _ = x
        if recover() != nil {
            println("spurious big closure recover")
            die()
        }
    }()
    defer function() {
        let mutable x: [integer; 100000] = ([integer; 100000])::zero()
        x[0] = 1
        x[99999] = 1
        _ = x
        if recover() == nil {
            println("missing big closure recover")
            die()
        }
    }()
    panic("6WithClosures")
}

function test7() {
    let mutable ok = false
    function() {
        defer function() {
            ok = true
        }()
        defer must_recover(7)
        panic(7)
    }()
    if not ok {
        println("did not run ok func")
        die()
    }
}

function varargs(mutable s: &integer, a: [integer]...) {
    *s = 0
    for v in a {
        *s += v
    }
    if recover() != nil {
        *s += 100
    }
}

function test8a() -> integer {
    let mutable r: integer = 0
    defer varargs(&r, 1, 2, 3)
    panic(0)
}

function test8b() -> integer {
    let mutable r: integer = 0
    defer varargs(&r, 4, 5, 6)
    return r
}

function test8() {
    if test8a() != 106 or test8b() != 15 {
        println("wrong value")
        die()
    }
}

export interface I {
    function m()
}

// pointer receiver, so no wrapper in i.M()
export struct T1 {}

export function (&T1).m() {
    must_recover_body(double_recover(), recover(), recover(), 9)
}

function test9() {
    let i: I = &T1 {}
    defer i.m()
    panic(9)
}

function test9reflect1() {
    let f = assert_as<() -> unit>(reflect::value_of(&T1 {}).method(0).interface())
    defer f()
    panic(9)
}

function test9reflect2() {
    let f = assert_as<(&T1) -> unit>(reflect::type_of(&T1 {}).method(0).func.interface())
    defer f(&T1 {})
    panic(9)
}

// word-sized value receiver, so no wrapper in i.M()
export type T2 = uintptr

export function (T2).m() {
    must_recover_body(double_recover(), recover(), recover(), 10)
}

function test10() {
    let i: I = 0 as T2
    defer i.m()
    panic(10)
}

function test10reflect1() {
    let f = assert_as<() -> unit>(reflect::value_of(0 as T2).method(0).interface())
    defer f()
    panic(10)
}

function test10reflect2() {
    let f = assert_as<(T2) -> unit>(reflect::type_of(0 as T2).method(0).func.interface())
    defer f(0 as T2)
    panic(10)
}

// tiny receiver, so basic wrapper in i.M()
export struct T3 {}

export function (T3).m() {
    must_recover_body(double_recover(), recover(), recover(), 11)
}

function test11() {
    let i: I = T3 {}
    defer i.m()
    panic(11)
}

function test11reflect1() {
    let f = assert_as<() -> unit>(reflect::value_of(T3 {}).method(0).interface())
    defer f()
    panic(11)
}

function test11reflect2() {
    let f = assert_as<(T3) -> unit>(reflect::type_of(T3 {}).method(0).func.interface())
    defer f(T3 {})
    panic(11)
}

// tiny receiver, so basic wrapper in i.M()
export struct T3deeper {}

export function (T3deeper).m() {
    badstate()
    must_recover_body(double_recover(), recover(), recover(), 111)
}

function test111() {
    let i: I = T3deeper {}
    defer i.m()
    panic(111)
}

export struct Tiny {}

export function (Tiny).m() {
    panic(112)
}

// i.M is a wrapper, and i.M panics.
// This is a torture test for an old implementation of recover that
// tried to deal with wrapper functions by doing some argument
// positioning math on both entry and exit. Doing anything on exit
// is a problem because sometimes functions exit via panic instead
// of an ordinary return, so panic would have to know to do the
// same math when unwinding the stack. It gets complicated fast.
// This particular test never worked with the old scheme, because
// panic never did the right unwinding math.
// The new scheme adjusts Panic.argp on entry to a wrapper.
// It has no exit work, so if a wrapper is interrupted by a panic,
// there's no cleanup that panic itself must do.
// This test just works now.
function badstate() {
    defer function() {
        recover()
    }()
    let i: I = Tiny {}
    i.m()
}

// large receiver, so basic wrapper in i.M()
export type T4 = [string; 2]

export function (T4).m() {
    must_recover_body(double_recover(), recover(), recover(), 12)
}

function test12() {
    let i: I = T4::zero()
    defer i.m()
    panic(12)
}

function test12reflect1() {
    let f = assert_as<() -> unit>(reflect::value_of(T4::zero()).method(0).interface())
    defer f()
    panic(12)
}

function test12reflect2() {
    let f = assert_as<(T4) -> unit>(reflect::type_of(T4::zero()).method(0).func.interface())
    defer f(T4::zero())
    panic(12)
}

// enormous receiver, so wrapper splits stack to call M
export type T5 = [byte; 8192]

export function (T5).m() {
    must_recover_body(double_recover(), recover(), recover(), 13)
}

function test13() {
    let i: I = T5::zero()
    defer i.m()
    panic(13)
}

function test13reflect1() {
    let f = assert_as<() -> unit>(reflect::value_of(T5::zero()).method(0).interface())
    defer f()
    panic(13)
}

function test13reflect2() {
    let f = assert_as<(T5) -> unit>(reflect::type_of(T5::zero()).method(0).func.interface())
    defer f(T5::zero())
    panic(13)
}

// enormous receiver + enormous method frame, so wrapper splits stack to call M,
// and then M splits stack to allocate its frame.
// recover must look back two frames to find the panic.
export type T6 = [byte; 8192]

let mutable global: byte

export function (T6).m() {
    let mutable x: [byte; 8192] = ([byte; 8192])::zero()
    x[0] = 1
    x[1] = 2
    for i in 0..<x.length() {
        global += x[i]
    }
    must_recover_body(double_recover(), recover(), recover(), 14)
}

function test14() {
    let i: I = T6::zero()
    defer i.m()
    panic(14)
}

function test14reflect1() {
    let f = assert_as<() -> unit>(reflect::value_of(T6::zero()).method(0).interface())
    defer f()
    panic(14)
}

function test14reflect2() {
    let f = assert_as<(T6) -> unit>(reflect::type_of(T6::zero()).method(0).func.interface())
    defer f(T6::zero())
    panic(14)
}

function reflect_func(args: [reflect::Value]) -> [reflect::Value] {
    must_recover_body(double_recover(), recover(), recover(), 15)
    return nil
}

function test15() {
    let f = assert_as<() -> unit>(reflect::make_func(reflect::type_of(nil as () -> unit), reflect_func).interface())
    defer f()
    panic(15)
}

function reflect_func2(args: [reflect::Value]) -> [reflect::Value] {
    (assert_as<() -> unit>(args[0].interface()))()
    return nil
}

function reflect_func3(args: [reflect::Value]) -> [reflect::Value] {
    {
        let v = recover()
        if v != nil {
            println("spurious recover", v)
            die()
        }
    }
    return nil
}

function test16() {
    defer must_recover(16)
    let f2 = assert_as<(() -> unit) -> unit>(reflect::make_func(reflect::type_of(nil as (() -> unit) -> unit), reflect_func2).interface())
    let f3 = assert_as<() -> unit>(reflect::make_func(reflect::type_of(nil as () -> unit), reflect_func3).interface())
    defer f2(f3)
    panic(16)
}
