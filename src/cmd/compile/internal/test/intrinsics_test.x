// Copyright 2022 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/cmd/compile/internal/test/intrinsics_test.go
module test

import math.bits
import testing

export function test_bit_len64(mutable t: &testing::T) {
    {
        let mutable i = 0
        while i <= 64 {
            let got = bits::len64(1 << i)
            let mutable want = i + 1
            if want == 65 {
                want = 0
            }
            if got != want {
                t.common.errorf("Len64(1<<%d) = %d, want %d", i, got, want)
            }
            i += 1
        }
    }
}

export function test_bit_len32(mutable t: &testing::T) {
    {
        let mutable i = 0
        while i <= 32 {
            let got = bits::len32(1 << i)
            let mutable want = i + 1
            if want == 33 {
                want = 0
            }
            if got != want {
                t.common.errorf("Len32(1<<%d) = %d, want %d", i, got, want)
            }
            i += 1
        }
    }
}

export function test_bit_len16(mutable t: &testing::T) {
    {
        let mutable i = 0
        while i <= 16 {
            let got = bits::len16(1 << i)
            let mutable want = i + 1
            if want == 17 {
                want = 0
            }
            if got != want {
                t.common.errorf("Len16(1<<%d) = %d, want %d", i, got, want)
            }
            i += 1
        }
    }
}

export function test_bit_len8(mutable t: &testing::T) {
    {
        let mutable i = 0
        while i <= 8 {
            let got = bits::len8(1 << i)
            let mutable want = i + 1
            if want == 9 {
                want = 0
            }
            if got != want {
                t.common.errorf("Len8(1<<%d) = %d, want %d", i, got, want)
            }
            i += 1
        }
    }
}
