// Copyright 2016 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/cmd/internal/obj/arm64/asm_arm64_test.go
module arm64

import testing
import unsafe as _

extern function testvmovs() -> (uint64, uint64)

extern function testvmovd() -> (uint64, uint64)

extern function testvmovq() -> (uint64, uint64)

//go:linkname test_vmov cmd/internal/obj/arm64.TestVMOV
export function test_vmov(mutable t: &testing::T) {
    let tests: [struct { op: string, vmov_func: () -> (uint64, uint64), want_a: uint64, want_b: uint64 }] = [struct { op: string, vmov_func: () -> (uint64, uint64), want_a: uint64, want_b: uint64 } {
        op: "VMOVS",
        vmov_func: testvmovs,
        want_a: 0x80402010,
        want_b: 0,
    }, struct { op: string, vmov_func: () -> (uint64, uint64), want_a: uint64, want_b: uint64 } {
        op: "VMOVD",
        vmov_func: testvmovd,
        want_a: 0x7040201008040201,
        want_b: 0,
    }, struct { op: string, vmov_func: () -> (uint64, uint64), want_a: uint64, want_b: uint64 } {
        op: "VMOVQ",
        vmov_func: testvmovq,
        want_a: 0x7040201008040201,
        want_b: 0x3040201008040201,
    }]
    for test in tests {
        let (got_a, got_b) = test.vmov_func()
        if got_a != test.want_a or got_b != test.want_b {
            t.errorf("%v: got: a=0x%x, b=0x%x, want: a=0x%x, b=0x%x", test.op, got_a, got_b, test.want_a, test.want_b)
        }
    }
}

extern function testmovk() -> uint64

//go:linkname test_movk cmd/internal/obj/arm64.TestMOVK
// test_movk makes sure MOVK with a very large constant works. See issue 52261.
export function test_movk(mutable t: &testing::T) {
    let x = testmovk()
    let want = (40000 << 48) as uint64
    if x != want {
        t.errorf("Got %x want %x\n", x, want)
    }
}

//go:linkname test_combined_inner cmd/internal/obj/arm64.testCombined
extern function test_combined_inner() -> (uint64, uint64)

//go:linkname test_combined cmd/internal/obj/arm64.TestCombined
export function test_combined(mutable t: &testing::T) {
    let (got1, got2) = test_combined_inner()
    let want1 = 0xaaaaaaaaaaaaaaab as uint64
    let want2 = 0x0ff019940ff00ff0 as uint64
    if got1 != want1 {
        t.errorf("First result, got %x want %x", got1, want1)
    }
    if got2 != want2 {
        t.errorf("First result, got %x want %x", got2, want2)
    }
}
