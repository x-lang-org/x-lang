// Copyright 2012 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/image/png/paeth_test.go
module png

import bytes
import math.rand
import testing

function slow_abs(x: integer) -> integer {
    if x < 0 {
        return -x
    }
    return x
}

// slow_paeth is a slow but simple implementation of the Paeth function.
// It is a straight port of the sample code in the PNG spec, section 9.4.
function slow_paeth(a: uint8, b: uint8, c: uint8) -> uint8 {
    let p = (a as integer) + (b as integer) - (c as integer)
    let pa = slow_abs(p - (a as integer))
    let pb = slow_abs(p - (b as integer))
    let pc = slow_abs(p - (c as integer))
    if pa <= pb and pa <= pc {
        return a
    } else if pb <= pc {
        return b
    }
    return c
}

// slow_filter_paeth is a slow but simple implementation of func filterPaeth.
function slow_filter_paeth(mutable cdat: [byte], pdat: [byte], bytes_per_pixel: integer) {
    {
        let mutable i = 0
        while i < bytes_per_pixel {
            cdat[i] += paeth(0, pdat[i], 0)
            i += 1
        }
    }
    {
        let mutable i = bytes_per_pixel
        while i < cdat.length() {
            cdat[i] += paeth(cdat[i - bytes_per_pixel], pdat[i], pdat[i - bytes_per_pixel])
            i += 1
        }
    }
}

export function test_paeth(mutable t: &testing::T) {
    {
        let mutable a = 0
        while a < 256 {
            {
                let mutable b = 0
                while b < 256 {
                    {
                        let mutable c = 0
                        while c < 256 {
                            let got = paeth(a as uint8, b as uint8, c as uint8)
                            let want = slow_paeth(a as uint8, b as uint8, c as uint8)
                            if got != want {
                                t.common.errorf("a, b, c = %d, %d, %d: got %d, want %d", a, b, c, got, want)
                            }
                            c += 15
                        }
                    }
                    b += 15
                }
            }
            a += 15
        }
    }
}

export function benchmark_paeth(b: &testing::B) {
    {
        let mutable i = 0
        while i < b.n {
            paeth((i >> 16) as uint8, (i >> 8) as uint8, i as uint8)
            i += 1
        }
    }
}

export function test_paeth_decode(mutable t: &testing::T) {
    let mutable pdat0 = ([byte])::with_length(32)
    let pdat1 = ([byte])::with_length(32)
    let pdat2 = ([byte])::with_length(32)
    let mutable cdat0 = ([byte])::with_length(32)
    let cdat1 = ([byte])::with_length(32)
    let cdat2 = ([byte])::with_length(32)
    let mutable r = rand::new(rand::new_source(1))
    {
        let mutable bytes_per_pixel = 1
        while bytes_per_pixel <= 8 {
            {
                let mutable i = 0
                while i < 100 {
                    for j in 0..<pdat0.length() {
                        pdat0[j] = r.uint32() as uint8
                        cdat0[j] = r.uint32() as uint8
                    }
                    pdat1.copy_from(pdat0)
                    pdat2.copy_from(pdat0)
                    cdat1.copy_from(cdat0)
                    cdat2.copy_from(cdat0)
                    filter_paeth(cdat1, pdat1, bytes_per_pixel)
                    slow_filter_paeth(cdat2, pdat2, bytes_per_pixel)
                    if not bytes::equal(cdat1, cdat2) {
                        t.common.errorf("bytesPerPixel: %d\npdat0: % x\ncdat0: % x\ngot:   % x\nwant:  % x", bytes_per_pixel, pdat0, cdat0, cdat1, cdat2)
                        break
                    }
                    i += 1
                }
            }
            bytes_per_pixel += 1
        }
    }
}
