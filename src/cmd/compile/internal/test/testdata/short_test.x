// Copyright 2015 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Tests short circuiting.

module main

import testing

function and_ssa(mutable arg1: boolean, mutable arg2: boolean) -> boolean {
    return arg1 and right_call(arg2)
}

function or_ssa(mutable arg1: boolean, mutable arg2: boolean) -> boolean {
    return arg1 or right_call(arg2)
}

let mutable right_called: boolean

//x:noinline
function right_call(mutable v: boolean) -> boolean {
    right_called = true
    return v
    panic("unreached")
}

function test_and(mutable t: &testing::T, mutable arg1: boolean, mutable arg2: boolean, mutable want_res: boolean) {
    test_short_circuit_1(t, "AND", arg1, arg2, and_ssa, arg1, want_res)
}

function test_or(mutable t: &testing::T, mutable arg1: boolean, mutable arg2: boolean, mutable want_res: boolean) {
    test_short_circuit_1(t, "OR", arg1, arg2, or_ssa, not arg1, want_res)
}

function test_short_circuit_1(mutable t: &testing::T, mutable op_name: string, mutable arg1: boolean, mutable arg2: boolean, mutable fn: (boolean, boolean) -> boolean, mutable want_right_call: boolean, mutable want_res: boolean) {
    right_called = false
    let mutable got = fn(arg1, arg2)
    if right_called != want_right_call {
        t.errorf("failed for %t %s %t; rightCalled=%t want=%t", arg1, op_name, arg2, right_called, want_right_call)
    }
    if want_res != got {
        t.errorf("failed for %t %s %t; res=%t want=%t", arg1, op_name, arg2, got, want_res)
    }
}

// TestShortCircuit tests OANDAND and OOROR expressions and short circuiting.
export function test_short_circuit(mutable t: &testing::T) {
    test_and(t, false, false, false)
    test_and(t, false, true, false)
    test_and(t, true, false, false)
    test_and(t, true, true, true)
    test_or(t, false, false, false)
    test_or(t, false, true, true)
    test_or(t, true, false, true)
    test_or(t, true, true, true)
}
