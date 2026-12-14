// errorcheckwithauto -0 -m -d=inlfuncswithclosures=1
//x:build !goexperiment.newinliner
// Copyright 2015 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// Test, using compiler diagnostic flags, that inlining is working.
// Compiles but does not run.

// X 0.0.1 — test/inline.x
module foo

import errors
import runtime
import unsafe

function add2(p: &byte, n: uintptr) -> &byte {
    return add1(p as unsafe::Pointer, n) as &byte
}

function add1(p: unsafe::Pointer, x: uintptr) -> unsafe::Pointer {
    return ((p as uintptr) + x) as unsafe::Pointer
}

function f(x: &byte) -> &byte {
    return add2(x, 1)
}

//x:noinline
function g(x: integer) -> integer {
    return x + 1
}

function h(x: integer) -> integer {
    return x + 2
}

function i(x: integer) -> integer {
    const Y = 2
    return x + Y
}

function j(x: integer) -> integer {
    when {
        x > 0 => {
            return x + 2
        }
        _ => {
            return x + 1
        }
    }
}

function f2() -> integer {
    let tmp1 = h
    let tmp2 = tmp1
    return tmp2(0)
}

let abc = errors::new("abc")

let mutable something_wrong: Error

// local closures can be inlined
function l(x: integer, y: integer) -> (integer, integer, Error) {
    let e = function(err: Error) -> (integer, integer, Error) {
        return (0, 0, err)
    }
    if x == y {
        e(something_wrong)
    } else {
        let f = e
        f(nil)
    }
    _ = e
    return (y, x, nil)
}

// any re-assignment prevents closure inlining
function m() -> integer {
    let mutable foo = function() -> integer {
        return 1
    }
    let x = foo()
    foo = function() -> integer {
        return 2
    }
    return x + foo()
}

// address taking prevents closure inlining
function n() -> integer {
    let mutable foo = function() -> integer {
        return 1
    }
    let bar = &foo
    let x = (*bar)() + foo()
    return x
}

// make sure assignment inside closure is detected
function o() -> integer {
    let mutable foo = function() -> integer {
        return 1
    }
    function(x: integer) {
        if x > 10 {
            foo = function() -> integer {
                return 2
            }
        }
    }(11)
    return foo()
}

function p() -> integer {
    return function() -> integer {
        return 42
    }()
}

function q(x: integer) -> integer {
    let foo = function() -> integer {
        return x * 2
    }
    _ = foo
    return foo()
}

function r(z: integer) -> integer {
    let foo = function(x: integer) -> integer {
        return x + z
    }
    let bar = function(x: integer) -> integer {
        return x + function(y: integer) -> integer {
            return 2 * y + x * z
        }(x)
    }
    (_, _) = (foo, bar)
    return foo(42) + bar(42)
}

function s0(mutable x: integer) -> integer {
    let foo = function() {
        x = x + 1
    }
    foo()
    _ = foo
    return x
}

function s1(mutable x: integer) -> integer {
    let foo = function() -> integer {
        return x
    }
    x = x + 1
    _ = foo
    return foo()
}

function switch_break(x: integer, y: integer) -> integer {
    let mutable n: integer = 0
    when x is {
        0 => {
            n = 1
            label 'done:
            when y is {
                0 => {
                    n += 10
                    break 'done
                }
            }
            n = 2
        }
    }
    return n
}

function switch_type(x: any) -> integer {
    when x is {
        integer => {
            return assert_as<integer>(x)
        }
        _ => {
            return 0
        }
    }
}

// Test that switches on constant things, with constant cases, only cost anything for
// the case that matches. See issue 50253.
function switch_const1(p: (string) -> unit) {
    const C = 1
    when C is {
        0 => {
            p("zero")
        }
        1 => {
            p("one")
        }
        2 => {
            p("two")
        }
        _ => {
            p("other")
        }
    }
}

function switch_const2() -> string {
    when runtime::GOOS is {
        "linux" => {
            return "Leenooks"
        }
        "windows" => {
            return "Windoze"
        }
        "darwin" => {
            return "MackBone"
        }
        "1" | "2" | "3" | "4" | "5" | "6" | "7" | "8" | "9" | "10" | "11" | "12" | "13" | "14" | "15" | "16" | "17" | "18" | "19" | "20" | "21" | "22" | "23" | "24" | "25" | "26" | "27" | "28" | "29" | "30" | "31" | "32" | "33" | "34" | "35" | "36" | "37" | "38" | "39" | "40" | "41" | "42" | "43" | "44" | "45" | "46" | "47" | "48" | "49" | "50" | "51" | "52" | "53" | "54" | "55" | "56" | "57" | "58" | "59" | "60" | "61" | "62" | "63" | "64" | "65" | "66" | "67" | "68" | "69" | "70" | "71" | "72" | "73" | "74" | "75" | "76" | "77" | "78" | "79" | "80" | "81" | "82" | "83" | "84" | "85" | "86" | "87" | "88" | "89" | "90" | "91" | "92" | "93" | "94" | "95" | "96" | "97" | "98" | "99" | "100" => {
            return "Numbers"
        }
        _ => {
            return "oh nose!"
        }
    }
}

function switch_const3() -> string {
    when runtime::GOOS is {
        "Linux" => {
            panic("Linux")
        }
        "Windows" => {
            panic("Windows")
        }
        "Darwin" => {
            panic("Darwin")
        }
        "1" | "2" | "3" | "4" | "5" | "6" | "7" | "8" | "9" | "10" | "11" | "12" | "13" | "14" | "15" | "16" | "17" | "18" | "19" | "20" | "21" | "22" | "23" | "24" | "25" | "26" | "27" | "28" | "29" | "30" | "31" | "32" | "33" | "34" | "35" | "36" | "37" | "38" | "39" | "40" | "41" | "42" | "43" | "44" | "45" | "46" | "47" | "48" | "49" | "50" | "51" | "52" | "53" | "54" | "55" | "56" | "57" | "58" | "59" | "60" | "61" | "62" | "63" | "64" | "65" | "66" | "67" | "68" | "69" | "70" | "71" | "72" | "73" | "74" | "75" | "76" | "77" | "78" | "79" | "80" | "81" | "82" | "83" | "84" | "85" | "86" | "87" | "88" | "89" | "90" | "91" | "92" | "93" | "94" | "95" | "96" | "97" | "98" | "99" | "100" => {
            panic("Numbers")
        }
        _ => {
            return "oh nose!"
        }
    }
}

function switch_const4() {
    const INT_SIZE = 32 << (~(0 as uint) >> 63)
    let want = function() -> string {
        when INT_SIZE is {
            32 => {
                return "32"
            }
            64 => {
                return "64"
            }
            _ => {
                panic("unreachable")
            }
        }
    }()
    _ = want
}

function inline_range_into_me(data: [integer]) {
    range_func(data, 12)
}

function range_func(xs: [integer], b: integer) -> integer {
    for (i, x) in xs {
        if x == b {
            return i
        }
    }
    return -1
}

export struct T {}

function (T).meth(_: integer, _: integer) {
}

function k() -> (T, integer, integer) {
    return (T {}, 0, 0)
}

function f3() {
    T::meth(k())
}

function small1() {
    runtime::gc()
}

function small2() -> integer {
    return runtime::gomaxprocs(0)
}

function small3(t: T) {
    t.meth2(3, 5)
}

function small4(t: T) {
    t.meth2(runtime::gomaxprocs(0), 5)
}

function (T).meth2(_: integer, _: integer) {
    runtime::gc()
    runtime::gc()
}

// Issue #29737 - make sure we can do inlining for a chain of recursive functions
function ee() {
    ff(100)
}

function ff(x: integer) {
    if x < 0 {
        return
    }
    gg(x - 1)
}

function gg(x: integer) {
    hh(x - 1)
}

function hh(x: integer) {
    ff(x - 1)
}

// Issue #14768 - make sure we can inline for loops.
function for1(fn: () -> boolean) {
    loop {
        if fn() {
            break
        } else {
            continue
        }
    }
}

function for2(fn: () -> boolean) {
    label 'loop:
    loop {
        if fn() {
            break 'loop
        } else {
            continue 'loop
        }
    }
}

// Issue #18493 - make sure we can do inlining of functions with a method value
export struct T1 {}

function (a: T1).meth(val: integer) -> integer {
    return val + 5
}

function get_meth(t1: T1) -> (integer) -> integer {
    return t1.meth
}

function ii() {
    let t1 = T1 {}
    let f = get_meth(t1)
    _ = f(3)
}

// Issue #42194 - make sure that functions evaluated in
// go and defer statements can be inlined.
function gd1(_: integer) {
    defer gd1(gd2())
    defer gd3()()
    concurrently { gd1(gd2()) }
    concurrently { gd3()() }
}

function gd2() -> integer {
    return 1
}

function gd3() -> () -> unit {
    return ii
}

// Issue #42788 - ensure ODEREF OCONVNOP* OADDR is low cost.
export function encode_quad(mutable d: [uint32], x: [float32; 6]) {
    _ = d[..<6]
    d[0] = float32bits(x[0])
    d[1] = float32bits(x[1])
    d[2] = float32bits(x[2])
    d[3] = float32bits(x[3])
    d[4] = float32bits(x[4])
    d[5] = float32bits(x[5])
}

// float32bits is a copy of math.Float32bits to ensure that
// these tests pass with `-gcflags=-l`.
function float32bits(mutable f: float32) -> uint32 {
    return *((&f) as unsafe::Pointer as &uint32)
}

// Ensure OCONVNOP is zero cost.
export function conv(v: uint64) -> uint64 {
    return conv2(conv2(conv2(v)))
}

function conv2(v: uint64) -> uint64 {
    return conv1(conv1(conv1(conv1(v))))
}

function conv1(v: uint64) -> uint64 {
    return v as uint64 as uint64 as uint64 as uint64 as uint64 as uint64 as uint64 as uint64 as uint64 as uint64 as uint64
}

function select1(x: Channel<boolean>, y: Channel<boolean>) -> integer {
    wait race {
        x.receive() => {
            return 1
        }
        y.receive() => {
            return 2
        }
    }
}

function select2(x: Channel<boolean>, y: Channel<boolean>) {
    label 'loop:
    wait race {
        x.receive() => {
            break 'loop
        }
        y.receive() => {
        }
    }
}

function inline_select2(x: Channel<boolean>, y: Channel<boolean>) {
    label 'loop:
    let mutable i = 0
    while i < 5 {
        if i == 3 {
            break 'loop
        }
        select2(x, y)
        i += 1
    }
}

// Issue #62211: inlining a function with unreachable "return"
// statements could trip up phi insertion.
function issue62211(x: boolean) {
    if issue62211_f(x) {
    }
    if issue62211_g(x) {
    }
    {
        let z = 0
        if false {
            panic(z)
        }
    }
}

function issue62211_f(x: boolean) -> boolean {
    if x or true {
        return true
    }
    return true
}

function issue62211_g(x: boolean) -> boolean {
    if x or true {
        return true
    } else {
        return true
    }
}
