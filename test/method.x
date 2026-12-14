// run
// Copyright 2009 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// Test simple methods of various types, with pointer and
// value receivers.

// X 0.0.1 — test/method.x
module main

export type S = string

export type S1 = string

export type I = integer

export type I1 = integer

export struct T {
    x: integer,
}

export type T1 = T

function (s: S).val() -> integer {
    return 1
}

function (s: &S1).val() -> integer {
    return 2
}

function (i: I).val() -> integer {
    return 3
}

function (i: &I1).val() -> integer {
    return 4
}

function (t: T).val() -> integer {
    return 7
}

function (t: &T1).val() -> integer {
    return 8
}

export interface Val {
    private function val() -> integer
}

function val(v: Val) -> integer {
    return v.val()
}

function main() {
    let mutable s: S = ""
    let mutable ps: &S1 = nil
    let mutable i: I = 0
    let mutable pi: &I1 = nil
    let mutable pt: &T1 = nil
    let t = T {}
    let mutable v: Val = nil
    if s.val() != 1 {
        println("s.val:", s.val())
        panic("fail")
    }
    if S::val(s) != 1 {
        println("S.val(s):", S::val(s))
        panic("fail")
    }
    if (&S)::val(&s) != 1 {
        println("(*S).val(s):", (&S)::val(&s))
        panic("fail")
    }
    if ps.val() != 2 {
        println("ps.val:", ps.val())
        panic("fail")
    }
    if (&S1)::val(ps) != 2 {
        println("(*S1).val(ps):", (&S1)::val(ps))
        panic("fail")
    }
    if i.val() != 3 {
        println("i.val:", i.val())
        panic("fail")
    }
    if I::val(i) != 3 {
        println("I.val(i):", I::val(i))
        panic("fail")
    }
    if (&I)::val(&i) != 3 {
        println("(*I).val(&i):", (&I)::val(&i))
        panic("fail")
    }
    if pi.val() != 4 {
        println("pi.val:", pi.val())
        panic("fail")
    }
    if (&I1)::val(pi) != 4 {
        println("(*I1).val(pi):", (&I1)::val(pi))
        panic("fail")
    }
    if t.val() != 7 {
        println("t.val:", t.val())
        panic("fail")
    }
    if pt.val() != 8 {
        println("pt.val:", pt.val())
        panic("fail")
    }
    if (&T1)::val(pt) != 8 {
        println("(*T1).val(pt):", (&T1)::val(pt))
        panic("fail")
    }
    if val(s) != 1 {
        println("val(s):", val(s))
        panic("fail")
    }
    if val(ps) != 2 {
        println("val(ps):", val(ps))
        panic("fail")
    }
    if val(i) != 3 {
        println("val(i):", val(i))
        panic("fail")
    }
    if val(pi) != 4 {
        println("val(pi):", val(pi))
        panic("fail")
    }
    if val(t) != 7 {
        println("val(t):", val(t))
        panic("fail")
    }
    if val(pt) != 8 {
        println("val(pt):", val(pt))
        panic("fail")
    }
    if Val::val(i) != 3 {
        println("Val.val(i):", Val::val(i))
        panic("fail")
    }
    v = i
    if Val::val(v) != 3 {
        println("Val.val(v):", Val::val(v))
        panic("fail")
    }
    let mutable zs = struct { export s: S } {}
    let mutable zps = struct { export s1: &S1 } {}
    let mutable zi = struct { export i: I } {}
    let mutable zpi = struct { export i1: &I1 } {}
    let mutable zpt = struct { export t1: &T1 } {}
    let mutable zt = struct { export t: T } {}
    let mutable zv = struct { export val: Val } {}
    if zs.s.val() != 1 {
        println("zs.val:", zs.s.val())
        panic("fail")
    }
    if zps.s1.val() != 2 {
        println("zps.val:", zps.s1.val())
        panic("fail")
    }
    if zi.i.val() != 3 {
        println("zi.val:", zi.i.val())
        panic("fail")
    }
    if zpi.i1.val() != 4 {
        println("zpi.val:", zpi.i1.val())
        panic("fail")
    }
    if zt.t.val() != 7 {
        println("zt.val:", zt.t.val())
        panic("fail")
    }
    if zpt.t1.val() != 8 {
        println("zpt.val:", zpt.t1.val())
        panic("fail")
    }
    if val(zs) != 1 {
        println("val(zs):", val(zs))
        panic("fail")
    }
    if val(zps) != 2 {
        println("val(zps):", val(zps))
        panic("fail")
    }
    if val(zi) != 3 {
        println("val(zi):", val(zi))
        panic("fail")
    }
    if val(zpi) != 4 {
        println("val(zpi):", val(zpi))
        panic("fail")
    }
    if val(zt) != 7 {
        println("val(zt):", val(zt))
        panic("fail")
    }
    if val(zpt) != 8 {
        println("val(zpt):", val(zpt))
        panic("fail")
    }
    zv.val = zi
    if zv.val.val() != 3 {
        println("zv.val():", zv.val.val())
        panic("fail")
    }
    if (&zs).s.val() != 1 {
        println("(&zs).val:", (&zs).s.val())
        panic("fail")
    }
    if (&zps).s1.val() != 2 {
        println("(&zps).val:", (&zps).s1.val())
        panic("fail")
    }
    if (&zi).i.val() != 3 {
        println("(&zi).val:", (&zi).i.val())
        panic("fail")
    }
    if (&zpi).i1.val() != 4 {
        println("(&zpi).val:", (&zpi).i1.val())
        panic("fail")
    }
    if (&zt).t.val() != 7 {
        println("(&zt).val:", (&zt).t.val())
        panic("fail")
    }
    if (&zpt).t1.val() != 8 {
        println("(&zpt).val:", (&zpt).t1.val())
        panic("fail")
    }
    if val(&zs) != 1 {
        println("val(&zs):", val(&zs))
        panic("fail")
    }
    if val(&zps) != 2 {
        println("val(&zps):", val(&zps))
        panic("fail")
    }
    if val(&zi) != 3 {
        println("val(&zi):", val(&zi))
        panic("fail")
    }
    if val(&zpi) != 4 {
        println("val(&zpi):", val(&zpi))
        panic("fail")
    }
    if val(&zt) != 7 {
        println("val(&zt):", val(&zt))
        panic("fail")
    }
    if val(&zpt) != 8 {
        println("val(&zpt):", val(&zpt))
        panic("fail")
    }
    zv.val = &zi
    if zv.val.val() != 3 {
        println("zv.val():", zv.val.val())
        panic("fail")
    }
    promotion()
}

export struct A {
    export b: B,
}

function (self_recv: A).f() {
    self_recv.b.c.f()
}

function (self_recv: &A).g() {
    self_recv.b.c.g()
}

function (self_recv: A).h() {
    self_recv.b.d.h()
}

function (self_recv: A).i() {
    self_recv.b.d.i()
}

export struct B {
    export c: C,
    export d: &D,
}

function (self_recv: B).f() {
    self_recv.c.f()
}

function (self_recv: &B).g() {
    self_recv.c.g()
}

function (self_recv: B).h() {
    self_recv.d.h()
}

function (self_recv: B).i() {
    self_recv.d.i()
}

export type C = integer

function (C).f() {
}

function (&C).g() {
}

export type D = integer

function (D).h() {
}

function (&D).i() {
}

function expect_panic() {
    {
        let r = recover()
        if r == nil {
            panic("expected nil dereference")
        }
    }
}

function promotion() {
    let mutable a = A {}
    a.b.c.f()
    a.b.c.g()
    function() {
        defer expect_panic()
        a.b.d.h()
    }()
    a.b.d.i()
    (a as A).b.c.f()
    function() {
        defer expect_panic()
        (a as A).b.d.h()
    }()
    (a as A).b.d.i()
    (&a).b.c.f()
    (&a).b.c.g()
    function() {
        defer expect_panic()
        (&a).b.d.h()
    }()
    (&a).b.d.i()
    let mutable c = &C::zero()
    c.f()
    c.g()
}
