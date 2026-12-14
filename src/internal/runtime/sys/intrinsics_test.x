// Copyright 2016 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/internal/runtime/sys/intrinsics_test.go
module sys_test

import internal.runtime.sys
import testing
import unsafe as _

//go:linkname test_trailing_zeros64 internal/runtime/sys.TestTrailingZeros64
export function test_trailing_zeros64(mutable t: &testing::T) {
    {
        let mutable i = 0
        while i <= 64 {
            let x = (5 as uint64) << (i as uint)
            {
                let got = sys::trailing_zeros64(x)
                if got != i {
                    t.errorf("TrailingZeros64(%d)=%d, want %d", x, got, i)
                }
            }
            i += 1
        }
    }
}

//go:linkname test_trailing_zeros32 internal/runtime/sys.TestTrailingZeros32
export function test_trailing_zeros32(mutable t: &testing::T) {
    {
        let mutable i = 0
        while i <= 32 {
            let x = (5 as uint32) << (i as uint)
            {
                let got = sys::trailing_zeros32(x)
                if got != i {
                    t.errorf("TrailingZeros32(%d)=%d, want %d", x, got, i)
                }
            }
            i += 1
        }
    }
}

//go:linkname test_bswap64 internal/runtime/sys.TestBswap64
export function test_bswap64(mutable t: &testing::T) {
    let x = 0x1122334455667788 as uint64
    let y = sys::bswap64(x)
    if y != 0x8877665544332211 {
        t.errorf("Bswap(%x)=%x, want 0x8877665544332211", x, y)
    }
}

//go:linkname test_bswap32 internal/runtime/sys.TestBswap32
export function test_bswap32(mutable t: &testing::T) {
    let x = 0x11223344 as uint32
    let y = sys::bswap32(x)
    if y != 0x44332211 {
        t.errorf("Bswap(%x)=%x, want 0x44332211", x, y)
    }
}
