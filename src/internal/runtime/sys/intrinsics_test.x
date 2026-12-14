// Copyright 2016 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/internal/runtime/sys/intrinsics_test.go
module sys_test

import internal.runtime.sys
import testing

export function test_trailing_zeros64(mutable t: &testing::T) {
    {
        let mutable i = 0
        while i <= 64 {
            let x = (5 as uint64) << (i as uint)
            {
                let got = sys::trailing_zeros64(x)
                if got != i {
                    t.common.errorf("TrailingZeros64(%d)=%d, want %d", x, got, i)
                }
            }
            i += 1
        }
    }
}

export function test_trailing_zeros32(mutable t: &testing::T) {
    {
        let mutable i = 0
        while i <= 32 {
            let x = (5 as uint32) << (i as uint)
            {
                let got = sys::trailing_zeros32(x)
                if got != i {
                    t.common.errorf("TrailingZeros32(%d)=%d, want %d", x, got, i)
                }
            }
            i += 1
        }
    }
}

export function test_bswap64(mutable t: &testing::T) {
    let x = 0x1122334455667788 as uint64
    let y = sys::bswap64(x)
    if y != 0x8877665544332211 {
        t.common.errorf("Bswap(%x)=%x, want 0x8877665544332211", x, y)
    }
}

export function test_bswap32(mutable t: &testing::T) {
    let x = 0x11223344 as uint32
    let y = sys::bswap32(x)
    if y != 0x44332211 {
        t.common.errorf("Bswap(%x)=%x, want 0x44332211", x, y)
    }
}
