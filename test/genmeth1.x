// run
// Copyright 2026 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// Verify that generic methods order type arguments correctly.

// X 0.0.1 — test/genmeth1.x
module main

import fmt
import strings

export struct S<A, B> {
    a: A,
    b: B,
}

function (s: S<A, B>).m() -> string {
    return type_str(s.a, s.b)
}

function (s: S<A, B>).n<C, D>() -> string {
    let c: C = C::zero()
    let d: D = D::zero()
    return type_str(s.a, s.b, c, d)
}

function type_str(args: [any]...) -> string {
    let mutable s = ""
    for (i, arg) in args {
        if i > 0 {
            s += "->"
        }
        s += strings::trim_prefix(fmt::sprintf("%T", arg), "main.")
    }
    return s
}

function main() {
    type T1 = int8
    type T2 = int16
    type T3 = int32
    type T4 = int64
    check(S<T1, T2> {}.m(), "T1->T2")
    check(S<T2, T1> {}.m(), "T2->T1")
    check(S<T1, T2> {}.n<T3, T4>(), "T1->T2->T3->T4")
    check(S<T4, T1> {}.n<T2, T3>(), "T4->T1->T2->T3")
    check(S<T3, T4> {}.n<T1, T2>(), "T3->T4->T1->T2")
    check(S<T2, T3> {}.n<T4, T1>(), "T2->T3->T4->T1")
    check(m_cal<T1, T2>(), "T1->T2")
    check(m_cal<T2, T1>(), "T2->T1")
    check(n_cal<T1, T2, T3, T4>(), "T1->T2->T3->T4")
    check(n_cal<T4, T1, T2, T3>(), "T4->T1->T2->T3")
    check(n_cal<T3, T4, T1, T2>(), "T3->T4->T1->T2")
    check(n_cal<T2, T3, T4, T1>(), "T2->T3->T4->T1")
    let mv1 = S<T1, T2> {}.m
    check(mv1(), "T1->T2")
    let mv2 = S<T2, T1> {}.m
    check(mv2(), "T2->T1")
    let mv3 = S<T1, T2> {}.n<T3, T4>
    check(mv3(), "T1->T2->T3->T4")
    let mv4 = S<T4, T1> {}.n<T2, T3>
    check(mv4(), "T4->T1->T2->T3")
    let mv5 = S<T3, T4> {}.n<T1, T2>
    check(mv5(), "T3->T4->T1->T2")
    let mv6 = S<T2, T3> {}.n<T4, T1>
    check(mv6(), "T2->T3->T4->T1")
    check(m_val<T1, T2>()(), "T1->T2")
    check(m_val<T2, T1>()(), "T2->T1")
    check(n_val<T1, T2, T3, T4>()(), "T1->T2->T3->T4")
    check(n_val<T4, T1, T2, T3>()(), "T4->T1->T2->T3")
    check(n_val<T3, T4, T1, T2>()(), "T3->T4->T1->T2")
    check(n_val<T2, T3, T4, T1>()(), "T2->T3->T4->T1")
    let me1 = (S<T1, T2>)::m
    check(me1(S<T1, T2> {}), "T1->T2")
    let me2 = (S<T2, T1>)::m
    check(me2(S<T2, T1> {}), "T2->T1")
    let me3 = (S<T1, T2>)::n<T3, T4>
    check(me3(S<T1, T2> {}), "T1->T2->T3->T4")
    let me4 = (S<T4, T1>)::n<T2, T3>
    check(me4(S<T4, T1> {}), "T4->T1->T2->T3")
    let me5 = (S<T3, T4>)::n<T1, T2>
    check(me5(S<T3, T4> {}), "T3->T4->T1->T2")
    let me6 = (S<T2, T3>)::n<T4, T1>
    check(me6(S<T2, T3> {}), "T2->T3->T4->T1")
    check(m_exp<T1, T2>()(S<T1, T2> {}), "T1->T2")
    check(m_exp<T2, T1>()(S<T2, T1> {}), "T2->T1")
    check(n_exp<T1, T2, T3, T4>()(S<T1, T2> {}), "T1->T2->T3->T4")
    check(n_exp<T4, T1, T2, T3>()(S<T4, T1> {}), "T4->T1->T2->T3")
    check(n_exp<T3, T4, T1, T2>()(S<T3, T4> {}), "T3->T4->T1->T2")
    check(n_exp<T2, T3, T4, T1>()(S<T2, T3> {}), "T2->T3->T4->T1")
}

function check(got: string, want: string) {
    if got != want {
        panic(fmt::sprintf("got %s, want %s", got, want))
    }
}

// piping type arguments via type parameters for dynamic dictionaries
function m_cal<A, B>() -> string {
    return S<A, B> {}.m()
}

function m_val<A, B>() -> () -> string {
    return S<A, B> {}.m
}

function m_exp<A, B>() -> (S<A, B>) -> string {
    return (S<A, B>)::m
}

function n_cal<A, B, C, D>() -> string {
    return S<A, B> {}.n<C, D>()
}

function n_val<A, B, C, D>() -> () -> string {
    return S<A, B> {}.n<C, D>
}

function n_exp<A, B, C, D>() -> (S<A, B>) -> string {
    return (S<A, B>)::n<C, D>
}
