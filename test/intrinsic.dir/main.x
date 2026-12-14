// Copyright 2016 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.1 — test/intrinsic.dir/main.x
module main

import fmt
import internal.runtime.sys as t

export let a: [uint64] = [0x0102030405060708, 0x1122334455667788]

export let b: [uint64] = [0x0807060504030201, 0x8877665544332211]

let mutable errors: integer

function logf(f: string, args: [any]...) {
    errors += 1
    fmt::printf(f, args...)
    if errors > 100 {
        panic("100 errors is plenty is enough")
    }
}

function test(i: integer, mutable x: uint64) {
    let mutable t = t::trailing_zeros64(x)
    if i != t {
        logf("TrailingZeros64(0x%x) expected %d but got %d\n", x, i, t)
    }
    x = -x
    t = t::trailing_zeros64(x)
    if i != t {
        logf("TrailingZeros64(0x%x) expected %d but got %d\n", x, i, t)
    }
    if i <= 32 {
        let mutable x32 = x as uint32
        let mutable t32 = t::trailing_zeros32(x32)
        if i != t32 {
            logf("TrailingZeros32(0x%x) expected %d but got %d\n", x32, i, t32)
        }
        x32 = -x32
        t32 = t::trailing_zeros32(x32)
        if i != t32 {
            logf("TrailingZeros32(0x%x) expected %d but got %d\n", x32, i, t32)
        }
    }
}

function main() {
    for i in 0..<a.length() {
        let x = a[i]
        let y = b[i]
        let x_1 = t::bswap64(x)
        let y_1 = t::bswap64(y)
        if y != x_1 {
            logf("Bswap64(0x%08x) expected 0x%08x but got 0x%08x\n", x, y, x_1)
        }
        if x != y_1 {
            logf("Bswap64(0x%08x) expected 0x%08x but got 0x%08x\n", y, x, y_1)
        }
        let x32 = x_1 as uint32
        let y32 = (y_1 >> 32) as uint32
        let x32_1 = t::bswap32(x32)
        let y32_1 = t::bswap32(y32)
        if y32 != x32_1 {
            logf("Bswap32(0x%08x) expected 0x%08x but got 0x%08x\n", x32, y32, x32_1)
        }
        if x32 != y32_1 {
            logf("Bswap32(0x%08x) expected 0x%08x but got 0x%08x\n", y32, x32, y32_1)
        }
    }
    if t::trailing_zeros32(0) != 32 {
        logf("TrailingZeros32(0) != 32")
    }
    if t::trailing_zeros64(0) != 64 {
        logf("TrailingZeros64(0) != 64")
    }
    {
        let mutable i = 0
        while i <= 64 {
            {
                let mutable j = 1 as uint64
                while j <= 255 {
                    {
                        let mutable k = 1 as uint64
                        while k <= 65537 {
                            let x = (j * k) << (i as uint)
                            test(i, x)
                            k += 128
                        }
                    }
                    j += 2
                }
            }
            i += 1
        }
    }
}
