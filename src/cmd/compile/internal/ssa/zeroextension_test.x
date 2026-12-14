// Copyright 2018 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/cmd/compile/internal/ssa/zeroextension_test.go
module ssa

import testing
import unsafe as _

struct ExtTest {
    f: (uint64, uint64) -> uint64,
    arg1: uint64,
    arg2: uint64,
    res: uint64,
    name: string,
}

//go:linkname ext_tests cmd/compile/internal/ssa.extTests
let ext_tests = ([ExtTest; 7]) { ExtTest {
    f: function(a: uint64, b: uint64) -> uint64 {
        let op1 = a as int32
        let op2 = b as int32
        return (op1 / op2) as uint32 as uint64
    },
    arg1: 0x1,
    arg2: 0xfffffffeffffffff,
    res: 0xffffffff,
    name: "div",
}, ExtTest {
    f: function(a: uint64, b: uint64) -> uint64 {
        let op1 = a as int32
        let op2 = b as int32
        return (op1 * op2) as uint32 as uint64
    },
    arg1: 0x1,
    arg2: 0x100000001,
    res: 0x1,
    name: "mul",
}, ExtTest {
    f: function(a: uint64, b: uint64) -> uint64 {
        let op1 = a as int32
        let op2 = b as int32
        return (op1 + op2) as uint32 as uint64
    },
    arg1: 0x1,
    arg2: 0xeeeeeeeeffffffff,
    res: 0x0,
    name: "add",
}, ExtTest {
    f: function(a: uint64, b: uint64) -> uint64 {
        let op1 = a as int32
        let op2 = b as int32
        return (op1 - op2) as uint32 as uint64
    },
    arg1: 0x1,
    arg2: 0xeeeeeeeeffffffff,
    res: 0x2,
    name: "sub",
}, ExtTest {
    f: function(a: uint64, b: uint64) -> uint64 {
        let op1 = a as int32
        let op2 = b as int32
        return (op1 | op2) as uint32 as uint64
    },
    arg1: 0x100000000000001,
    arg2: 0xfffffffffffffff,
    res: 0xffffffff,
    name: "or",
}, ExtTest {
    f: function(a: uint64, b: uint64) -> uint64 {
        let op1 = a as int32
        let op2 = b as int32
        return (op1 ^ op2) as uint32 as uint64
    },
    arg1: 0x100000000000001,
    arg2: 0xfffffffffffffff,
    res: 0xfffffffe,
    name: "xor",
}, ExtTest {
    f: function(a: uint64, b: uint64) -> uint64 {
        let op1 = a as int32
        let op2 = b as int32
        return (op1 & op2) as uint32 as uint64
    },
    arg1: 0x100000000000001,
    arg2: 0x100000000000001,
    res: 0x1,
    name: "and",
} }

//go:linkname test_zero_extension cmd/compile/internal/ssa.TestZeroExtension
export function test_zero_extension(mutable t: &testing::T) {
    for x in ext_tests {
        let r = x.f(x.arg1, x.arg2)
        if x.res != r {
            t.errorf("%s: got %d want %d", x.name, r, x.res)
        }
    }
}
