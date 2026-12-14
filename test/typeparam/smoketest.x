// compile
// Copyright 2020 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// This file checks simple code using type parameters.

// X 0.0.1 — test/typeparam/smoketest.x
module smoketest

// type parameters for functions
function f1<P>() {
}

function f2<P1, P2, P3>() {
}

function f3<P>(x: P, y: T1<integer>) {
}

// type parameters for types
export struct T1<P> {}

export struct T2<P1, P2, P3> {}

export interface T3<P> {}

// type instantiations
type _ = T1<integer>

type _ = T2<integer, string, struct {}>

type _ = T3<boolean>

// methods
function (T1<P>).m1() {
}

function (T1<_>).m2() {
}

function (x: T2<P1, P2, P3>).m() {
}

// type lists
interface _ {
    // satisfies: integer | float32 | string
    private function m1()
    private function m2()
    private function m3()
}

// embedded instantiated types
struct _ {
    f1: integer,
    f2: integer,
    export t1: T1<integer>,
    export t2: T2<integer, string, struct {}>,
    export t3: T3<boolean>,
}

function (self_recv: _).m() {
    self_recv.t2.m()
}

function (self_recv: _).m1() {
    self_recv.t1.m1()
}

function (self_recv: _).m2() {
    self_recv.t1.m2()
}

interface _ extends T3<boolean> {
    private function m1()
    private function m2()
}
