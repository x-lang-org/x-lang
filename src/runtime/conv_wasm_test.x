// Copyright 2020 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/runtime/conv_wasm_test.go
module runtime_test

import testing
import unsafe as _

let mutable res: int64

let mutable ures: uint64

//go:linkname test_float_truncation runtime.TestFloatTruncation
export function test_float_truncation(mutable t: &testing::T) {
    let testdata: [struct { input: float, conv_int64: int64, conv_u_int64: uint64, overflow: boolean }] = [
        struct { input: float, conv_int64: int64, conv_u_int64: uint64, overflow: boolean } { input: 0x7fffffffffffffff, conv_int64: 0x7fffffffffffffff, conv_u_int64: 0x8000000000000000 },
        struct { input: float, conv_int64: int64, conv_u_int64: uint64, overflow: boolean } { input: 0x8000000000000000, conv_int64: 0x7fffffffffffffff, conv_u_int64: 0x8000000000000000 },
        struct { input: float, conv_int64: int64, conv_u_int64: uint64, overflow: boolean } { input: 0x7ffffffffffffffe, conv_int64: 0x7fffffffffffffff, conv_u_int64: 0x8000000000000000 },
        struct { input: float, conv_int64: int64, conv_u_int64: uint64, overflow: boolean } { input: -0x8000000000000000, conv_int64: -0x8000000000000000, conv_u_int64: 0 },
        struct { input: float, conv_int64: int64, conv_u_int64: uint64, overflow: boolean } { input: -0x8000000000000001, conv_int64: -0x8000000000000000, conv_u_int64: 0 },
        struct { input: float, conv_int64: int64, conv_u_int64: uint64, overflow: boolean } { input: -0x7fffffffffffffff, conv_int64: -0x8000000000000000, conv_u_int64: 0 },
        struct { input: float, conv_int64: int64, conv_u_int64: uint64, overflow: boolean } { input: 0x7ffffffffffffdff, conv_int64: 0x7ffffffffffffc00, conv_u_int64: 0x7ffffffffffffc00 },
        struct { input: float, conv_int64: int64, conv_u_int64: uint64, overflow: boolean } { input: 0x7ffffffffffffe00, conv_int64: 0x7fffffffffffffff, conv_u_int64: 0x8000000000000000 },
        struct { input: float, conv_int64: int64, conv_u_int64: uint64, overflow: boolean } { input: 0x7ffffffffffffdfe, conv_int64: 0x7ffffffffffffc00, conv_u_int64: 0x7ffffffffffffc00 },
        struct { input: float, conv_int64: int64, conv_u_int64: uint64, overflow: boolean } { input: -0x7ffffffffffffdff, conv_int64: -0x7ffffffffffffc00, conv_u_int64: 0 },
        struct { input: float, conv_int64: int64, conv_u_int64: uint64, overflow: boolean } { input: -0x7ffffffffffffe00, conv_int64: -0x8000000000000000, conv_u_int64: 0 },
        struct { input: float, conv_int64: int64, conv_u_int64: uint64, overflow: boolean } { input: -0x7ffffffffffffdfe, conv_int64: -0x7ffffffffffffc00, conv_u_int64: 0 },
        struct { input: float, conv_int64: int64, conv_u_int64: uint64, overflow: boolean } { input: 0xffffffffffffffff, conv_int64: 0x7fffffffffffffff, conv_u_int64: 0xffffffffffffffff },
        struct { input: float, conv_int64: int64, conv_u_int64: uint64, overflow: boolean } { input: 0x10000000000000000, conv_int64: 0x7fffffffffffffff, conv_u_int64: 0xffffffffffffffff },
        struct { input: float, conv_int64: int64, conv_u_int64: uint64, overflow: boolean } { input: 0xfffffffffffffffe, conv_int64: 0x7fffffffffffffff, conv_u_int64: 0xffffffffffffffff },
        struct { input: float, conv_int64: int64, conv_u_int64: uint64, overflow: boolean } { input: 0xfffffffffffffbff, conv_int64: 0x7fffffffffffffff, conv_u_int64: 0xfffffffffffff800 },
        struct { input: float, conv_int64: int64, conv_u_int64: uint64, overflow: boolean } { input: 0xfffffffffffffc00, conv_int64: 0x7fffffffffffffff, conv_u_int64: 0xffffffffffffffff },
        struct { input: float, conv_int64: int64, conv_u_int64: uint64, overflow: boolean } { input: 0xfffffffffffffbfe, conv_int64: 0x7fffffffffffffff, conv_u_int64: 0xfffffffffffff800 }
    ]
    for item in testdata {
        {
            let got = item.input as int64
            let want = item.conv_int64
            if got != want {
                t.errorf("int64(%f): got %x, want %x", item.input, got, want)
            }
        }
        {
            let got = item.input as uint64
            let want = item.conv_u_int64
            if got != want {
                t.errorf("uint64(%f): got %x, want %x", item.input, got, want)
            }
        }
    }
}
