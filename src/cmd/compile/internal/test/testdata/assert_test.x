// Copyright 2015 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Tests type assertion expressions and statements

module main

import runtime
import testing

export struct S {
}
export struct U {
}
export interface I {
    function f()
}

let mutable s: &S
let mutable u: &U

export function (mutable s_1: &S).f() {
}

export function (mutable u_1: &U).f() {
}

function e2t_ssa(mutable e: any) -> &U {
    return assert_as<&U>(e)
}

function i2t_ssa(mutable i: I) -> &U {
    return assert_as<&U>(i)
}

function test_asserte2_t_ok(mutable t: &testing::T) {
    {
        let mutable got = e2t_ssa(u)
        if got != u {
            t.errorf("e2t_ssa(u)=%v want %v", got, u)
        }
    }
}

function test_asserte2_t_panic(mutable t: &testing::T) {
    let mutable got: &U = nil
    defer function() {
        if got != nil {
            t.errorf("e2t_ssa(s)=%v want nil", got)
        }
        let mutable e = recover()
        let (mutable err, mutable ok) = try_as<&runtime::TypeAssertionError>(e)
        if not ok {
            t.errorf("e2t_ssa(s) panic type %T", e)
        }
        let mutable want = "interface conversion: interface {} is *main.S, not *main.U"
        if err.error() != want {
            t.errorf("e2t_ssa(s) wrong error, want '%s', got '%s'", want, err.error())
        }
    }()
    got = e2t_ssa(s)
    t.errorf("e2t_ssa(s) should panic")
}

function test_asserti2_t_ok(mutable t: &testing::T) {
    {
        let mutable got = i2t_ssa(u)
        if got != u {
            t.errorf("i2t_ssa(u)=%v want %v", got, u)
        }
    }
}

function test_asserti2_t_panic(mutable t: &testing::T) {
    let mutable got: &U = nil
    defer function() {
        if got != nil {
            t.errorf("i2t_ssa(s)=%v want nil", got)
        }
        let mutable e = recover()
        let (mutable err, mutable ok) = try_as<&runtime::TypeAssertionError>(e)
        if not ok {
            t.errorf("i2t_ssa(s) panic type %T", e)
        }
        let mutable want = "interface conversion: main.I is *main.S, not *main.U"
        if err.error() != want {
            t.errorf("i2t_ssa(s) wrong error, want '%s', got '%s'", want, err.error())
        }
    }()
    got = i2t_ssa(s)
    t.errorf("i2t_ssa(s) should panic")
}

function e2t2_ssa(mutable e: any) -> (&U, boolean) {
    let (mutable u_1, mutable ok) = try_as<&U>(e)
    return (u_1, ok)
}

function i2t2_ssa(mutable i: I) -> (&U, boolean) {
    let (mutable u_1, mutable ok) = try_as<&U>(i)
    return (u_1, ok)
}

function test_asserte2_t2(mutable t: &testing::T) {
    {
        let (mutable got, mutable ok) = e2t2_ssa(u)
        if not ok or (got != u) {
            t.errorf("e2t2_ssa(u)=(%v, %v) want (%v, %v)", got, ok, u, true)
        }
    }
    {
        let (mutable got_1, mutable ok_1) = e2t2_ssa(s)
        if ok_1 or (got_1 != nil) {
            t.errorf("e2t2_ssa(s)=(%v, %v) want (%v, %v)", got_1, ok_1, nil, false)
        }
    }
}

function test_asserti2_t2(mutable t: &testing::T) {
    {
        let (mutable got, mutable ok) = i2t2_ssa(u)
        if not ok or (got != u) {
            t.errorf("i2t2_ssa(u)=(%v, %v) want (%v, %v)", got, ok, u, true)
        }
    }
    {
        let (mutable got_1, mutable ok_1) = i2t2_ssa(s)
        if ok_1 or (got_1 != nil) {
            t.errorf("i2t2_ssa(s)=(%v, %v) want (%v, %v)", got_1, ok_1, nil, false)
        }
    }
}

// TestTypeAssertion tests type assertions.
export function test_type_assertion(mutable t: &testing::T) {
    test_asserte2_t_ok(t)
    test_asserte2_t_panic(t)
    test_asserti2_t_ok(t)
    test_asserti2_t_panic(t)
    test_asserte2_t2(t)
    test_asserti2_t2(t)
}
