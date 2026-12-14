// run
// Copyright 2018 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// (-0)+0 should be 0, not -0.

// X 0.0.1 — test/fixedbugs/issue27718.x
module main

//x:noinline
function add64(x: float) -> float {
    return x + 0
}

function test_add64() {
    let zero: float = 0.0
    let inf = 1.0 / zero
    let neg_zero = -1 / inf
    if 1 / add64(neg_zero) != inf {
        panic("negZero+0 != posZero (64 bit)")
    }
}

//x:noinline
function sub64(x: float) -> float {
    return x - 0
}

function test_sub64() {
    let zero: float = 0.0
    let inf = 1.0 / zero
    let neg_zero = -1 / inf
    if 1 / sub64(neg_zero) != -inf {
        panic("negZero-0 != negZero (64 bit)")
    }
}

//x:noinline
function neg64(x: float) -> float {
    return -x
}

function test_neg64() {
    let zero: float = 0.0
    let inf = 1.0 / zero
    let neg_zero = -1 / inf
    if 1 / neg64(neg_zero) != inf {
        panic("-negZero != posZero (64 bit)")
    }
}

//x:noinline
function add32(x: float32) -> float32 {
    return x + 0
}

function test_add32() {
    let zero: float32 = 0.0
    let inf = 1.0 / zero
    let neg_zero = -1 / inf
    if 1 / add32(neg_zero) != inf {
        panic("negZero+0 != posZero (32 bit)")
    }
}

//x:noinline
function sub32(x: float32) -> float32 {
    return x - 0
}

function test_sub32() {
    let zero: float32 = 0.0
    let inf = 1.0 / zero
    let neg_zero = -1 / inf
    if 1 / sub32(neg_zero) != -inf {
        panic("negZero-0 != negZero (32 bit)")
    }
}

//x:noinline
function neg32(x: float32) -> float32 {
    return -x
}

function test_neg32() {
    let zero: float32 = 0.0
    let inf = 1.0 / zero
    let neg_zero = -1 / inf
    if 1 / neg32(neg_zero) != inf {
        panic("-negZero != posZero (32 bit)")
    }
}

function main() {
    test_add64()
    test_sub64()
    test_neg64()
    test_add32()
    test_sub32()
    test_neg32()
}
