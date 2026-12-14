// errorcheck -0 -N -m -l
// Copyright 2010 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// Test, using compiler diagnostic flags, that the escape analysis is working.
// Compiles but does not run.  Inlining is disabled.
// Registerization is disabled too (-N), which should
// have no effect on escape analysis.

// X 0.0.1 — test/escape2n.x
module foo

import fmt
import unsafe

let mutable gxx: &integer

function foo1(mutable x: integer) {
    gxx = &x
}

function foo2(yy: &integer) {
    gxx = yy
}

function foo3(mutable x: integer) -> &integer {
    return &x
}

export type T = &T

function foo3b(mutable t: T) {
    *t = t
}

// xx isn't going anywhere, so use of yy is ok
function foo4(mutable xx: &integer, yy: &integer) {
    xx = yy
}

// xx isn't going anywhere, so taking address of yy is ok
function foo5(mutable xx: &&integer, mutable yy: &integer) {
    xx = &yy
}

function foo6(mutable xx: &&integer, yy: &integer) {
    *xx = yy
}

function foo7(mutable xx: &&integer, yy: &integer) {
    **xx = *yy
}

function foo8(mutable xx: &integer, yy: &integer) -> integer {
    xx = yy
    return *xx
}

function foo9(mutable xx: &integer, yy: &integer) -> &integer {
    xx = yy
    return xx
}

function foo10(mutable xx: &integer, yy: &integer) {
    *xx = *yy
}

function foo11() -> integer {
    let mutable x = 0
    let mutable y = 42
    let mutable xx = &x
    let yy = &y
    *xx = *yy
    return x
}

let mutable xxx: &&integer

function foo12(yyy: &&integer) {
    xxx = yyy
}

// Must treat yyy as leaking because *yyy leaks, and the escape analysis
// summaries in exported metadata do not distinguish these two cases.
function foo13(yyy: &&integer) {
    *xxx = *yyy
}

function foo14(yyy: &&integer) {
    **xxx = **yyy
}

function foo15(mutable yy: &integer) {
    xxx = &yy
}

function foo16(yy: &integer) {
    *xxx = yy
}

function foo17(yy: &integer) {
    **xxx = *yy
}

function foo18(mutable y: integer) {
    *xxx = &y
}

function foo19(y: integer) {
    **xxx = y
}

export struct Bar {
    i: integer,
    ii: &integer,
}

export function new_bar() -> &Bar {
    return &Bar { i: 42, ii: nil }
}

export function new_barp(x: &integer) -> &Bar {
    return &Bar { i: 42, ii: x }
}

export function new_barp2(x: &integer) -> &Bar {
    return &Bar { i: *x, ii: nil }
}

export function (b: &Bar).no_leak() -> integer {
    return *b.ii
}

export function (mutable b: &Bar).leak() -> &integer {
    return &b.i
}

export function (b: &Bar).also_no_leak() -> &integer {
    return b.ii
}

export function (b: Bar).also_leak() -> &integer {
    return b.ii
}

export function (mutable b: Bar).leaks_too() -> &integer {
    let mutable v = 0
    b.ii = &v
    return b.ii
}

export function (mutable b: &Bar).leaks_a_bit() -> &integer {
    let mutable v = 0
    b.ii = &v
    return b.ii
}

export function (mutable b: Bar).still_no_leak() -> integer {
    let mutable v = 0
    b.ii = &v
    return b.i
}

function go_leak(mutable b: &Bar) {
    concurrently { b.no_leak() }
}

export struct Bar2 {
    i: [integer; 12],
    ii: [integer],
}

export function new_bar2() -> &Bar2 {
    return &Bar2 { i: ([integer; 12]) { 42 }, ii: nil }
}

export function (b: &Bar2).no_leak() -> integer {
    return b.i[0]
}

export function (b: &Bar2).leak() -> [integer] {
    return b.i[..]
}

export function (b: &Bar2).also_no_leak() -> [integer] {
    return b.ii[0..<1]
}

export function (b: Bar2).again_no_leak() -> [integer; 12] {
    return b.i
}

export function (mutable b: &Bar2).leak_self() {
    b.ii = b.i[0..<4]
}

export function (mutable b: &Bar2).leak_self2() {
    let mutable buf: [integer] = nil
    buf = b.i[0..]
    b.ii = buf
}

function foo21() -> () -> integer {
    let x = 42
    return function() -> integer {
        return x
    }
}

function foo21a() -> () -> integer {
    let mutable x = 42
    return function() -> integer {
        x += 1
        return x
    }
}

function foo22() -> integer {
    let x = 42
    return function() -> integer {
        return x
    }()
}

function foo23(x: integer) -> () -> integer {
    return function() -> integer {
        return x
    }
}

function foo23a(x: integer) -> () -> integer {
    let f = function() -> integer {
        return x
    }
    return f
}

function foo23b(x: integer) -> &() -> integer {
    let mutable f = function() -> integer {
        return x
    }
    return &f
}

function foo23c(mutable x: integer) -> () -> integer {
    return function() -> integer {
        x += 1
        return x
    }
}

function foo24(x: integer) -> integer {
    return function() -> integer {
        return x
    }()
}

let mutable x: &integer

function fooleak(xx: &integer) -> integer {
    x = xx
    return *x
}

function foonoleak(xx: &integer) -> integer {
    return *x + *xx
}

function foo31(mutable x: integer) -> integer {
    return fooleak(&x)
}

function foo32(mutable x: integer) -> integer {
    return foonoleak(&x)
}

export struct Foo {
    xx: &integer,
    x: integer,
}

export let mutable f: Foo

let mutable pf: &Foo

function (f: &Foo).fooleak() {
    pf = f
}

function (f_1: &Foo).foonoleak() {
    f.x = f_1.x
}

export function (mutable f: &Foo).leak() {
    f.fooleak()
}

export function (mutable f: &Foo).no_leak() {
    f.foonoleak()
}

function foo41(mutable x: integer) {
    f.xx = &x
}

function (mutable f: &Foo).foo42(mutable x: integer) {
    f.xx = &x
}

function foo43(mutable f: &Foo, mutable x: integer) {
    f.xx = &x
}

function foo44(yy: &integer) {
    f.xx = yy
}

function (f_1: &Foo).foo45() {
    f.x = f_1.x
}

// See foo13 above for explanation of why f leaks.
function (f_1: &Foo).foo46() {
    f.xx = f_1.xx
}

function (mutable f: &Foo).foo47() {
    f.xx = &f.x
}

let mutable ptr_slice: [&integer]

function foo50(i: &integer) {
    ptr_slice[0] = i
}

let mutable ptr_map: {&integer: &integer}

function foo51(i: &integer) {
    ptr_map[i] = i
}

function indaddr1(mutable x: integer) -> &integer {
    return &x
}

function indaddr2(mutable x: &integer) -> &integer {
    return *(&x)
}

function indaddr3(mutable x: &int32) -> &integer {
    return *((&x) as unsafe::Pointer as &&integer)
}

export function float32bits(mutable f: float32) -> uint32 {
    return *((&f) as unsafe::Pointer as &uint32)
}

export function float32frombits(mutable b: uint32) -> float32 {
    return *((&b) as unsafe::Pointer as &float32)
}

export function float64bits(mutable f: float) -> uint64 {
    return *((&f) as unsafe::Pointer as &uint64)
}

export function float64frombits(mutable b: uint64) -> float {
    return *((&b) as unsafe::Pointer as &float)
}

// contrast with
function float64bitsptr(mutable f: float) -> &uint64 {
    return (&f) as unsafe::Pointer as &uint64
}

function float64ptrbitsptr(f: &float) -> &uint64 {
    return f as unsafe::Pointer as &uint64
}

function typesw(i: any) -> &integer {
    when i is {
        &integer as val => {
            return val
        }
        &int8 as val => {
            let mutable v = (*val) as integer
            return &v
        }
    }
    return nil
}

function exprsw(i: &integer) -> &integer {
    {
        let j = i
        when *j + 110 is {
            12 => {
                return j
            }
            42 => {
                return nil
            }
        }
    }
    return nil
}

// assigning to an array element is like assigning to the array
function foo60(i: &integer) -> &integer {
    let mutable a: [&integer; 12] = ([&integer; 12])::zero()
    a[0] = i
    return a[1]
}

function foo60a(i: &integer) -> &integer {
    let mutable a: [&integer; 12] = ([&integer; 12])::zero()
    a[0] = i
    return nil
}

// assigning to a struct field  is like assigning to the struct
function foo61(i: &integer) -> &integer {
    struct S {
        a: &integer,
        b: &integer,
    }
    let mutable s = S {}
    s.a = i
    return s.b
}

function foo61a(i: &integer) -> &integer {
    struct S {
        a: &integer,
        b: &integer,
    }
    let mutable s = S {}
    s.a = i
    return nil
}

// assigning to a struct field is like assigning to the struct but
// here this subtlety is lost, since s.a counts as an assignment to a
// track-losing dereference.
function foo62(i: &integer) -> &integer {
    struct S {
        a: &integer,
        b: &integer,
    }
    let mutable s = &S {}
    s.a = i
    return nil
}

export interface M {
    function m()
}

function foo63(m: M) {
}

function foo64(m: M) {
    m.m()
}

function foo64b(m: M) {
    defer m.m()
}

export type MV = integer

export function (MV).m() {
}

function foo65() {
    let mutable mv: MV = 0
    foo63(&mv)
}

function foo66() {
    let mutable mv: MV = 0
    foo64(&mv)
}

function foo67() {
    let mv: MV = 0
    foo63(mv)
}

function foo68() {
    let mv: MV = 0
    foo64(mv)
}

function foo69(m: M) {
    foo64(m)
}

function foo70(mv1: &MV, mutable m: M) {
    m = mv1
    foo64(m)
}

function foo71(x: &integer) -> [&integer] {
    let mutable y: [&integer] = nil
    y = y.appending(x)
    return y
}

function foo71a(mutable x: integer) -> [&integer] {
    let mutable y: [&integer] = nil
    y = y.appending(&x)
    return y
}

function foo72() {
    let mutable x: integer = 0
    let mutable y: [&integer; 1] = ([&integer; 1])::zero()
    y[0] = &x
}

function foo72aa() -> [&integer; 10] {
    let mutable x: integer = 0
    let mutable y: [&integer; 10] = ([&integer; 10])::zero()
    y[0] = &x
    return y
}

function foo72a() {
    let mutable y: [&integer; 10] = ([&integer; 10])::zero()
    {
        let mutable i = 0
        while i < 10 {
            let mutable x = i
            y[i] = &x
            i += 1
        }
    }
    return
}

function foo72b() -> [&integer; 10] {
    let mutable y: [&integer; 10] = ([&integer; 10])::zero()
    {
        let mutable i = 0
        while i < 10 {
            let mutable x = i
            y[i] = &x
            i += 1
        }
    }
    return y
}

// issue 2145
function foo73() {
    let s = [3, 2, 1]
    for v in s {
        let vv = v
        defer function() {
            println(vv)
        }()
    }
}

function foo731() {
    let s = [3, 2, 1]
    for v in s {
        let mutable vv = v
        defer function() {
            vv = 42
            println(vv)
        }()
    }
}

function foo74() {
    let s = [3, 2, 1]
    for v in s {
        let vv = v
        let fn = function() {
            println(vv)
        }
        defer fn()
    }
}

function foo74a() {
    let s = [3, 2, 1]
    for v in s {
        let mutable vv = v
        let fn = function() {
            vv += 1
            println(vv)
        }
        defer fn()
    }
}

// issue 3975
function foo74b() {
    let mutable array: [() -> unit; 3] = ([() -> unit; 3])::zero()
    let s = [3, 2, 1]
    for (i, v) in s {
        let vv = v
        array[i] = function() {
            println(vv)
        }
    }
}

function foo74c() {
    let mutable array: [() -> unit; 3] = ([() -> unit; 3])::zero()
    let s = [3, 2, 1]
    for (i, v) in s {
        let mutable vv = v
        array[i] = function() {
            println(&vv)
        }
    }
}

function myprint(y: &integer, x: [any]...) -> &integer {
    return y
}

function myprint1(y: &integer, mutable x: [any]...) -> &any {
    return &x[0]
}

function foo75(z: &integer) {
    myprint(z, 1, 2, 3)
}

function foo75a(z: &integer) {
    myprint1(z, 1, 2, 3)
}

function foo75esc(z: &integer) {
    gxx = myprint(z, 1, 2, 3)
}

function foo75aesc(z: &integer) {
    let mutable ppi: &&any = nil
    *ppi = myprint1(z, 1, 2, 3)
}

function foo75aesc1(z: &integer) {
    sink = myprint1(z, 1, 2, 3)
}

function foo76(z: &integer) {
    myprint(nil, z)
}

function foo76a(z: &integer) {
    myprint1(nil, z)
}

function foo76b() {
    myprint(nil, 1, 2, 3)
}

function foo76c() {
    myprint1(nil, 1, 2, 3)
}

function foo76d() {
    defer myprint(nil, 1, 2, 3)
}

function foo76e() {
    defer myprint1(nil, 1, 2, 3)
}

function foo76f() {
    loop {
        defer myprint(nil, 1, 2, 3)
    }
}

function foo76g() {
    loop {
        defer myprint1(nil, 1, 2, 3)
    }
}

function foo77(z: [any]) {
    myprint(nil, z...)
}

function foo77a(z: [any]) {
    myprint1(nil, z...)
}

function foo77b(z: [any]) {
    let mutable ppi: &&any = nil
    *ppi = myprint1(nil, z...)
}

function foo77c(z: [any]) {
    sink = myprint1(nil, z...)
}

function dotdotdot() {
    let mutable i = 0
    myprint(nil, &i)
    let mutable j = 0
    myprint1(nil, &j)
}

function foo78(mutable z: integer) -> &integer {
    return &z
}

function foo78a(mutable z: integer) -> &integer {
    let mutable y = &z
    let x = &y
    return *x
}

function foo79() -> &integer {
    return &integer::zero()
}

function foo80() -> &integer {
    let mutable z: &integer = nil
    loop {
        z = &integer::zero()
    }
    _ = z
    return nil
}

function foo81() -> &integer {
    loop {
        let z = &integer::zero()
        _ = z
    }
    return nil
}

function tee(p: &integer) -> (&integer, &integer) {
    return (p, p)
}

function noop(x: &integer, y: &integer) {
}

function foo82() {
    let mutable x: integer = 0
    let mutable y: integer = 0
    let mutable z: integer = 0
    concurrently { noop(tee(&z)) }
    concurrently { noop(&x, &y) }
    loop {
        let mutable u: integer = 0
        let mutable v: integer = 0
        let mutable w: integer = 0
        defer noop(tee(&u))
        defer noop(&v, &w)
    }
}

export interface Fooer {
    function foo()
}

export struct LimitedFooer {
    export fooer: Fooer,
    export n: int64,
}

export function (self_recv: LimitedFooer).foo() {
    self_recv.fooer.foo()
}

export function limit_fooer(r: Fooer, n: int64) -> Fooer {
    return &LimitedFooer { fooer: r, n: n }
}

function foo90(x: &integer) -> {&integer: &integer} {
    return { nil: x }
}

function foo91(x: &integer) -> {&integer: &integer} {
    return { x: nil }
}

function foo92(x: &integer) -> [&integer; 2] {
    return ([&integer; 2]) { x, nil }
}

// does not leak c
function foo93(c: Channel<&integer>) -> &integer {
    for v in c {
        return v
    }
    return nil
}

// does not leak m
function foo94(m: {&integer: &integer}, b: boolean) -> &integer {
    for (k, v) in m {
        if b {
            return k
        }
        return v
    }
    return nil
}

// does leak x
function foo95(mutable m: {&integer: &integer}, x: &integer) {
    m[x] = x
}

// does not leak m but does leak content
function foo96(m: [&integer]) -> &integer {
    return m[0]
}

// does leak m
function foo97(m: [&integer; 1]) -> &integer {
    return m[0]
}

// does not leak m
function foo98(m: {integer: &integer}) -> &integer {
    return m[0]
}

// does leak m
function foo99(m: &[&integer; 1]) -> [&integer] {
    return m[..]
}

// does not leak m
function foo100(m: [&integer]) -> &integer {
    for v in m {
        return v
    }
    return nil
}

// does leak m
function foo101(m: [&integer; 1]) -> &integer {
    for v in m {
        return v
    }
    return nil
}

// does not leak m
function foo101a(m: [&integer; 1]) -> &integer {
    for i in 0..<m.length() {
        return &i
    }
    return nil
}

// does leak x
function foo102(mutable m: [&integer], x: &integer) {
    m[0] = x
}

// does not leak x
function foo103(mutable m: [&integer; 1], x: &integer) {
    m[0] = x
}

let mutable y: [&integer]

// does not leak x but does leak content
function foo104(x: [&integer]) {
    y.copy_from(x)
}

// does not leak x but does leak content
function foo105(x: [&integer]) {
    _ = y.extend(x)
}

// does leak x
function foo106(x: &integer) {
    _ = y.appending(x)
}

function foo107(x: &integer) -> {&integer: &integer} {
    return { x: nil }
}

function foo108(x: &integer) -> {&integer: &integer} {
    return { nil: x }
}

function foo109(x: &integer) -> &integer {
    let m = { x: nil }
    for k in m.keys() {
        return k
    }
    return nil
}

function foo110(x: &integer) -> &integer {
    let m = { nil: x }
    return m[nil]
}

function foo111(x: &integer) -> &integer {
    let m: [&integer] = [x]
    return m[0]
}

function foo112(x: &integer) -> &integer {
    let m = ([&integer; 1]) { x }
    return m[0]
}

function foo113(x: &integer) -> &integer {
    let m = Bar { ii: x }
    return m.ii
}

function foo114(x: &integer) -> &integer {
    let m = &Bar { ii: x }
    return m.ii
}

function foo115(x: &integer) -> &integer {
    return ((x as unsafe::Pointer as uintptr) + 1) as unsafe::Pointer as &integer
}

function foo116(b: boolean) -> &integer {
    if b {
        let mutable x = 1
        return &x
    } else {
        let mutable y = 1
        return &y
    }
    return nil
}

function foo117(unknown: (any) -> unit) {
    let mutable x = 1
    unknown(&x)
}

function foo118(unknown: (&integer) -> unit) {
    let mutable x = 1
    unknown(&x)
}

extern function external(_: &integer)

function foo119(x: &integer) {
    external(x)
}

function foo120() {
    label 'l1:
    label 'l2:
    label 'l3:
    label 'l4:
    label 'l5:
    label 'l6:
    label 'l7:
    label 'l8:
    label 'l9:
    label 'l10:
    label 'l11:
    label 'l12:
    label 'l13:
    label 'l14:
    label 'l15:
    label 'l16:
    label 'l17:
    label 'l18:
    label 'l19:
    label 'l20:
    label 'l21:
    label 'l22:
    label 'l23:
    label 'l24:
    label 'l25:
    label 'l26:
    label 'l27:
    label 'l28:
    label 'l29:
    label 'l30:
    label 'l31:
    label 'l32:
    label 'l33:
    label 'l34:
    label 'l35:
    label 'l36:
    label 'l37:
    label 'l38:
    label 'l39:
    label 'l40:
    label 'l41:
    label 'l42:
    label 'l43:
    label 'l44:
    label 'l45:
    label 'l46:
    label 'l47:
    label 'l48:
    label 'l49:
    label 'l50:
    label 'l51:
    label 'l52:
    label 'l53:
    label 'l54:
    label 'l55:
    label 'l56:
    label 'l57:
    label 'l58:
    label 'l59:
    label 'l60:
    label 'l61:
    label 'l62:
    label 'l63:
    label 'l64:
    label 'l65:
    label 'l66:
    label 'l67:
    label 'l68:
    label 'l69:
    label 'l70:
    label 'l71:
    label 'l72:
    label 'l73:
    label 'l74:
    label 'l75:
    label 'l76:
    label 'l77:
    label 'l78:
    label 'l79:
    label 'l80:
    label 'l81:
    label 'l82:
    label 'l83:
    label 'l84:
    label 'l85:
    label 'l86:
    label 'l87:
    label 'l88:
    label 'l89:
    label 'l90:
    label 'l91:
    label 'l92:
    label 'l93:
    label 'l94:
    label 'l95:
    label 'l96:
    label 'l97:
    label 'l98:
    label 'l99:
    label 'l100:
    jump 'l1
    jump 'l2
    jump 'l3
    jump 'l4
    jump 'l5
    jump 'l6
    jump 'l7
    jump 'l8
    jump 'l9
    jump 'l10
    jump 'l11
    jump 'l12
    jump 'l13
    jump 'l14
    jump 'l15
    jump 'l16
    jump 'l17
    jump 'l18
    jump 'l19
    jump 'l20
    jump 'l21
    jump 'l22
    jump 'l23
    jump 'l24
    jump 'l25
    jump 'l26
    jump 'l27
    jump 'l28
    jump 'l29
    jump 'l30
    jump 'l31
    jump 'l32
    jump 'l33
    jump 'l34
    jump 'l35
    jump 'l36
    jump 'l37
    jump 'l38
    jump 'l39
    jump 'l40
    jump 'l41
    jump 'l42
    jump 'l43
    jump 'l44
    jump 'l45
    jump 'l46
    jump 'l47
    jump 'l48
    jump 'l49
    jump 'l50
    jump 'l51
    jump 'l52
    jump 'l53
    jump 'l54
    jump 'l55
    jump 'l56
    jump 'l57
    jump 'l58
    jump 'l59
    jump 'l60
    jump 'l61
    jump 'l62
    jump 'l63
    jump 'l64
    jump 'l65
    jump 'l66
    jump 'l67
    jump 'l68
    jump 'l69
    jump 'l70
    jump 'l71
    jump 'l72
    jump 'l73
    jump 'l74
    jump 'l75
    jump 'l76
    jump 'l77
    jump 'l78
    jump 'l79
    jump 'l80
    jump 'l81
    jump 'l82
    jump 'l83
    jump 'l84
    jump 'l85
    jump 'l86
    jump 'l87
    jump 'l88
    jump 'l89
    jump 'l90
    jump 'l91
    jump 'l92
    jump 'l93
    jump 'l94
    jump 'l95
    jump 'l96
    jump 'l97
    jump 'l98
    jump 'l99
    jump 'l100
}

function foo121() {
    {
        let mutable i = 0
        while i < 10 {
            defer myprint(nil, i)
            concurrently { myprint(nil, i) }
            i += 1
        }
    }
}

// same as foo121 but check across import
function foo121b() {
    {
        let mutable i = 0
        while i < 10 {
            defer fmt::printf("%d", i)
            concurrently { fmt::printf("%d", i) }
            i += 1
        }
    }
}

// a harmless forward jump
function foo122() {
    let mutable i: &integer = nil
    jump 'l1
    label 'l1:
    i = &integer::zero()
    _ = i
}

// a backward jump, increases loopdepth
function foo123() {
    let mutable i: &integer = nil
    label 'l1:
    i = &integer::zero()
    jump 'l1
    _ = i
}

function foo124(mutable x: &&integer) {
    let mutable i: integer = 0
    let p = &i
    function() {
        *x = p
    }()
}

function foo125(ch: Channel<&integer>) {
    let mutable i: integer = 0
    let p = &i
    function() {
        ch.send(p)
    }()
}

function foo126() {
    let mutable px: &integer = nil
    loop {
        let mutable i: integer = 0
        function() {
            px = &i
        }()
    }
    _ = px
}

let mutable px: &integer

function foo127() {
    let mutable i: integer = 0
    let p = &i
    let q = p
    px = q
}

function foo128() {
    let mutable i: integer = 0
    let p = &i
    let q = p
    _ = q
}

function foo129() {
    let mutable i: integer = 0
    let p = &i
    function() {
        let q = p
        function() {
            let r = q
            px = r
        }()
    }()
}

function foo130() {
    loop {
        let mutable i: integer = 0
        function() {
            px = &i
        }()
    }
}

function foo131() {
    let mutable i: integer = 0
    function() {
        px = &i
    }()
}

function foo132() {
    let mutable i: integer = 0
    concurrently { function() {
        px = &i
    }() }
}

function foo133() {
    let mutable i: integer = 0
    defer function() {
        px = &i
    }()
}

function foo134() {
    let mutable i: integer = 0
    let p = &i
    function() {
        let q = p
        function() {
            let r = q
            _ = r
        }()
    }()
}

function foo135() {
    let mutable i: integer = 0
    let p = &i
    concurrently { function() {
        let q = p
        function() {
            let r = q
            _ = r
        }()
    }() }
}

function foo136() {
    let mutable i: integer = 0
    let p = &i
    concurrently { function() {
        let q = p
        function() {
            let r = q
            px = r
        }()
    }() }
}

function foo137() {
    let mutable i: integer = 0
    let p = &i
    function() {
        let q = p
        concurrently { function() {
            let r = q
            _ = r
        }() }
    }()
}

function foo138() -> &byte {
    struct T {
        x: [byte; 1],
    }
    let mutable t = &T {}
    return &t.x[0]
}

function foo139() -> &byte {
    struct T {
        x: struct { y: byte },
    }
    let mutable t = &T {}
    return &t.x.y
}

// issue 4751
function foo140() -> any {
    struct T {
        export x: string,
    }
    struct U {
        export x: string,
        export t: &T,
    }
    let t = &T {}
    return U { x: t.x, t: t }
}

//x:linkname f1 main.F1
export extern function f1(_: [byte])

//x:linkname f2 main.F2
export extern function f2(_: [byte])

//x:linkname f3 main.F3
export extern function f3(x: [byte])

//x:linkname f4 main.F4
export extern function f4(x: [byte])

//x:linkname g main.G
export function g() {
    let buf1: [byte; 10] = ([byte; 10])::zero()
    f1(buf1[..])
    let buf2: [byte; 10] = ([byte; 10])::zero()
    f2(buf2[..])
    let buf3: [byte; 10] = ([byte; 10])::zero()
    f3(buf3[..])
    let buf4: [byte; 10] = ([byte; 10])::zero()
    f4(buf4[..])
}

export struct Tm {
    x: integer,
}

export function (t: &Tm).m() {
}

function foo141() {
    let mutable f: () -> unit = nil
    let t = &Tm {}
    f = t.m
    _ = f
}

let mutable gf: () -> unit

function foo142() {
    let t = &Tm {}
    gf = t.m
}

// issue 3888.
function foo143() {
    {
        let mutable i = 0
        while i < 1000 {
            function() {
                {
                    let mutable i = 0
                    while i < 1 {
                        let mutable t = Tm {}
                        t.m()
                        i += 1
                    }
                }
            }()
            i += 1
        }
    }
}

extern function foo144a(_: &integer)

function foo144() {
    let mutable x: integer = 0
    foo144a(&x)
    let mutable y: integer = 0
    foo144b(&y)
}

extern function foo144b(_: &integer)

export struct List {
    export next: &List,
}

function foo145(mutable l: List) {
    let mutable p: &List = nil
    {
        p = &l
        while p.next != nil {
            p = p.next
        }
    }
}

function foo146(mutable l: List) {
    let mutable p: &List = nil
    p = &l
    while p.next != nil {
        p = p.next
    }
}

function foo147(mutable l: List) {
    let mutable p: &List = nil
    p = &l
    while p.next != nil {
        p = p.next
    }
}

function foo148(mutable l: List) {
    {
        let mutable p = &l
        while p.next != nil {
            p = p.next
        }
    }
}

function foo149(mutable l: List) {
    let mutable p: &List = nil
    loop {
        {
            p = &l
            while p.next != nil {
                p = p.next
            }
        }
    }
}

let mutable save150: [byte]

function foo150(x: [byte]...) {
    save150 = x
}

function bar150() {
    foo150(1, 2, 3)
}

let mutable save151: &integer

function foo151(x: &integer) {
    save151 = x
}

function bar151() {
    let mutable a: [integer; 64] = ([integer; 64])::zero()
    a[4] = 101
    foo151(&(&a)[4..<8][0])
}

function bar151b() {
    let a: [integer; 10] = ([integer; 10])::zero()
    let mutable b = a[..]
    foo151(&b[4..<8][0])
}

function bar151c() {
    let mutable a: [integer; 64] = ([integer; 64])::zero()
    a[4] = 101
    foo151(&(&a)[4..<8].clip()[0])
}

function bar151d() {
    let a: [integer; 10] = ([integer; 10])::zero()
    let mutable b = a[..]
    foo151(&b[4..<8].clip()[0])
}

export struct U {
    s: &string,
}

export function (u: &U).string() -> &string {
    return u.s
}

export struct V {
    s: &string,
}

//x:linkname new_v main.NewV
export function new_v(mutable u: U) -> &V {
    return &V { s: u.string() }
}

function foo152() {
    let mutable a = "a"
    let u = U { s: &a }
    let v = new_v(u)
    println(v)
}

function foo153(v: any) -> &integer {
    when v is {
        integer as x => {
            return &x
        }
    }
    panic(0)
}

//x:linkname f_inner main.f
function f_inner() -> (integer, &integer) {
    let mutable x: integer = 0
    let mutable y: &integer = nil
    y = &x
    return (x, y)
}

//x:linkname g_inner main.g
function g_inner() -> any {
    let mutable x: any = nil
    x = &x
    return x
}

let mutable sink: any

export struct Lit {
    p: &integer,
}

//x:linkname ptrlit_noescape main.ptrlitNoescape
function ptrlit_noescape() {
    let mutable i = 0
    let x = &Lit { p: &i }
    _ = x
}

//x:linkname ptrlit_no_escape2 main.ptrlitNoEscape2
function ptrlit_no_escape2() {
    let mutable i = 0
    let x = &Lit { p: &i }
    sink = *x
}

//x:linkname ptrlit_escape main.ptrlitEscape
function ptrlit_escape() {
    let mutable i = 0
    let x = &Lit { p: &i }
    sink = x
}

export struct Buffer {
    arr: [byte; 64],
    arr_ptr: &[byte; 64],
    buf1: [byte],
    buf2: [byte],
    str1: string,
    str2: string,
}

function (mutable b: &Buffer).foo() {
    b.buf1 = b.buf1[1..<2]
    b.buf1 = b.buf1[1..<2].with_max_capacity(3)
    b.buf1 = b.buf2[1..<2]
    b.buf1 = b.buf2[1..<2].with_max_capacity(3)
}

function (mutable b: &Buffer).bar() {
    b.buf1 = b.arr[1..<2]
}

function (mutable b: &Buffer).array_ptr() {
    b.buf1 = b.arr_ptr[1..<2]
    b.buf1 = b.arr_ptr[1..<2].with_max_capacity(3)
}

function (mutable b: &Buffer).baz() {
    b.str1 = b.str1[1..<2]
    b.str1 = b.str2[1..<2]
}

function (b: &Buffer).bat() {
    let mutable o = &Buffer {}
    o.buf1 = b.buf1[1..<2]
    sink = o
}

function quux(mutable sp: &string, mutable bp: &[byte]) {
    *sp = (*sp)[1..<2]
    *bp = (*bp)[1..<2]
}

export struct StructWithString {
    p: &integer,
    s: string,
}

//x:linkname field_flow_tracking main.fieldFlowTracking
// This is escape analysis false negative.
// We assign the pointer to x.p but leak x.s. Escape analysis coarsens flows
// to just x, and thus &i looks escaping.
function field_flow_tracking() {
    let mutable x = StructWithString {}
    let mutable i = 0
    x.p = &i
    sink = x.s
}

function slicebytetostring0() {
    let b = ([byte])::with_length(20)
    let s = b as string
    _ = s
}

function slicebytetostring1() {
    let b = ([byte])::with_length(20)
    let s = b as string
    let s1 = s[0..<1]
    _ = s1
}

function slicebytetostring2() {
    let b = ([byte])::with_length(20)
    let s = b as string
    let mutable s1 = s[0..<1]
    sink = &s1
}

function slicebytetostring3() {
    let b = ([byte])::with_length(20)
    let s = b as string
    let s1 = s[0..<1]
    sink = s1
}

function addstr0() {
    let s0 = "a"
    let s1 = "b"
    let s = s0 + s1
    _ = s
}

function addstr1() {
    let s0 = "a"
    let s1 = "b"
    let mutable s = "c"
    s += s0 + s1
    _ = s
}

function addstr2() {
    let b = ([byte])::with_length(20)
    let s0 = "a"
    let s = (b as string) + s0
    _ = s
}

function addstr3() {
    let s0 = "a"
    let s1 = "b"
    let s = s0 + s1
    let s2 = s[0..<1]
    sink = s2
}

function intstring0() -> boolean {
    let x = '0'
    let s = x as string
    return s == "0"
}

function intstring1() -> string {
    let x = '0'
    let s = x as string
    return s
}

function intstring2() {
    let x = '0'
    let mutable s = x as string
    sink = &s
}

function stringtoslicebyte0() {
    let s = "foo"
    let x = s as [byte]
    _ = x
}

function stringtoslicebyte1() -> [byte] {
    let s = "foo"
    return s as [byte]
}

function stringtoslicebyte2() {
    let s = "foo"
    sink = s as [byte]
}

function stringtoslicerune0() {
    let s = "foo"
    let x = s as [character]
    _ = x
}

function stringtoslicerune1() -> [character] {
    let s = "foo"
    return s as [character]
}

function stringtoslicerune2() {
    let s = "foo"
    sink = s as [character]
}

function slicerunetostring0() {
    let r: [character] = [1, 2, 3]
    let s = r as string
    _ = s
}

function slicerunetostring1() -> string {
    let r: [character] = [1, 2, 3]
    return r as string
}

function slicerunetostring2() {
    let r: [character] = [1, 2, 3]
    sink = r as string
}

function makemap0() {
    let mutable m = ({integer: integer})::new()
    m[0] = 0
    m[1] += 1
    m.remove(1)
    sink = m[0]
}

function makemap1() -> {integer: integer} {
    return ({integer: integer})::new()
}

function makemap2() {
    let m = ({integer: integer})::new()
    sink = m
}

//x:linkname nonescaping_eface main.nonescapingEface
function nonescaping_eface(m: {any: boolean}) -> boolean {
    return m["foo"]
}

//x:linkname nonescaping_iface main.nonescapingIface
function nonescaping_iface(m: {M: boolean}) -> boolean {
    return m[0 as MV]
}

function issue10353() {
    let x = &integer::zero()
    issue10353a(x)()
}

function issue10353a(x: &integer) -> () -> unit {
    return function() {
        println(*x)
    }
}

function issue10353b() {
    let mutable f: () -> unit = nil
    loop {
        let x = &integer::zero()
        f = function() {
            println(*x)
        }
    }
    _ = f
}

function issue11387(x: integer) -> () -> integer {
    let f = function() -> integer {
        return x
    }
    let slice1: [() -> integer] = [f]
    let slice2 = ([() -> integer])::with_length(1)
    slice2.copy_from(slice1)
    return slice2[0]
}

function issue12397(mutable x: integer, mutable y: integer) {
    if false {
        gxx = &x
    } else {
        gxx = &y
    }
    if true {
        gxx = &y
    } else {
        gxx = &x
    }
}
