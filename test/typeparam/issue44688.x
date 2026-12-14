// run
// Copyright 2021 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// derived & expanded from cmd/compile/internal/types2/testdata/fixedbugs/issue44688.go2

// X 0.0.1 — test/typeparam/issue44688.x
module main

export struct A1<T> {
    val: T,
}

function (mutable p: &A1<T>).m1(val: T) {
    p.val = val
}

export interface A2<T> {
    private function m2(_: T)
}

export struct B1<T> {
    filler: integer,
    export a1: &A1<T>,
    export a2: A2<T>,
}

function (self_recv: B1<T>).m1(val: T) {
    self_recv.a1.m1(val)
}

function (self_recv: B1<T>).m2(p_0: T) {
    self_recv.a2.m2(p_0)
}

export interface B2<T> extends A2<T> {}

export struct ImpA2<T> {
    f: T,
}

function (mutable a2: &ImpA2<T>).m2(s: T) {
    a2.f = s
}

export struct C<T> {
    filler1: integer,
    filler2: integer,
    export b1: B1<T>,
}

function (self_recv: C<T>).m1(val: T) {
    self_recv.b1.a1.m1(val)
}

function (self_recv: C<T>).m2(p_0: T) {
    self_recv.b1.a2.m2(p_0)
}

export struct D<T> {
    filler1: integer,
    filler2: integer,
    filler3: integer,
    export c: C<T>,
}

function (self_recv: D<T>).m1(val: T) {
    self_recv.c.b1.a1.m1(val)
}

function (self_recv: D<T>).m2(p_0: T) {
    self_recv.c.b1.a2.m2(p_0)
}

function test1<T>(arg: T) {
    let mutable b1 = B1<T> {}
    b1.a1 = &A1<T> {}
    b1.a2 = &ImpA2<T> {}
    b1.a1.m1(arg)
    b1.a1.m1(arg)
    b1.a2.m2(arg)
    b1.a2.m2(arg)
    let mutable b2: B2<T> = nil
    b2 = &ImpA2<T> {}
    b2.m2(arg)
    let mutable d = D<T> {}
    d.c.b1.a1 = &A1<T> {}
    d.c.b1.a2 = &ImpA2<T> {}
    d.c.b1.a1.m1(arg)
    d.c.b1.a2.m2(arg)
    let m1x = B1<T>::m1
    m1x(b1, arg)
    let m1v = b1.a1.m1
    m1v(arg)
    let m2v = b1.a2.m2
    m2v(arg)
    let b2v = b2.m2
    b2v(arg)
}

function test2() {
    let mutable b1 = B1<string> {}
    b1.a1 = &A1<string> {}
    b1.a2 = &ImpA2<string> {}
    b1.a1.m1("")
    b1.a1.m1("")
    b1.a2.m2("")
    b1.a2.m2("")
    let mutable b2: B2<string> = nil
    b2 = &ImpA2<string> {}
    b2.m2("")
    let mutable d = D<string> {}
    d.c.b1.a1 = &A1<string> {}
    d.c.b1.a2 = &ImpA2<string> {}
    d.c.b1.a1.m1("")
    d.c.b1.a2.m2("")
    let m1x = B1<string>::m1
    m1x(b1, "")
    let m2x = B2<string>::m2
    m2x(b2, "")
    let m1v = b1.a1.m1
    m1v("")
    let m2v = b1.a2.m2
    m2v("")
    let b2v = b2.m2
    b2v("")
}

export struct A<T> {}

function (&A<T>).f(_: T) {
}

export struct B<T> {
    export a: A<T>,
}

function (self_recv: &B<T>).f(p_0: T) {
    self_recv.a.f(p_0)
}

function test3() {
    let mutable b = B<string> {}
    b.a.f("")
    b.a.f("")
}

function main() {
    test1<string>("")
    test2()
    test3()
}
