// Copyright 2016 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// This test makes sure that naming named
// return variables in a return statement works.
// See issue #14904.

module main

import runtime
import testing

// Our heap-allocated object that will be GC'd incorrectly.
// Note that we always check the second word because that's
// where 0xdeaddeaddeaddead is written.
export type B = [integer; 4]

// small (SSAable) array
export type A1 = [&B; 3]

//x:noinline
function f1() -> A1 {
    let mutable t: A1 = ([&B; 3])::zero()
    t[0] = &B { 91, 92, 93, 94 }
    runtime::gc()
    return t
}

// large (non-SSAable) array
export type A2 = [&B; 8]

//x:noinline
function f2() -> A2 {
    let mutable t: A2 = ([&B; 8])::zero()
    t[0] = &B { 91, 92, 93, 94 }
    runtime::gc()
    return t
}

// small (SSAable) struct
export struct A3 {
    a: &B,
    b: &B,
    c: &B,
}

//x:noinline
function f3() -> A3 {
    let mutable t: A3 = A3 {}
    t.a = &B { 91, 92, 93, 94 }
    runtime::gc()
    return t
}

// large (non-SSAable) struct
export struct A4 {
    a: &B,
    b: &B,
    c: &B,
    d: &B,
    e: &B,
    f: &B,
}

//x:noinline
function f4() -> A4 {
    let mutable t: A4 = A4 {}
    t.a = &B { 91, 92, 93, 94 }
    runtime::gc()
    return t
}

let mutable sink: &B

function f5() -> integer {
    let mutable b_1 = &B { 91, 92, 93, 94 }
    let mutable t = A4 { a: b_1, b: nil, c: nil, d: nil, e: nil, f: nil }
    sink = b_1
    sink = nil
    runtime::gc()
    t = t
    return t.a[1]
}

export function test_named_return(mutable t: &testing::T) {
    {
        let mutable v = f1()[0][1]
        if v != 92 {
            t.errorf("f1()[0][1]=%d, want 92\n", v)
        }
    }
    {
        let mutable v_1 = f2()[0][1]
        if v_1 != 92 {
            t.errorf("f2()[0][1]=%d, want 92\n", v_1)
        }
    }
    {
        let mutable v_2 = f3().a[1]
        if v_2 != 92 {
            t.errorf("f3().a[1]=%d, want 92\n", v_2)
        }
    }
    {
        let mutable v_3 = f4().a[1]
        if v_3 != 92 {
            t.errorf("f4().a[1]=%d, want 92\n", v_3)
        }
    }
    {
        let mutable v_4 = f5()
        if v_4 != 92 {
            t.errorf("f5()=%d, want 92\n", v_4)
        }
    }
}
