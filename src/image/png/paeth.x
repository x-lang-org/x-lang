// Copyright 2012 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/image/png/paeth.go
module png

// INT_SIZE is either 32 or 64.
const INT_SIZE = 32 << (~(0 as uint) >> 63)

function abs(x: integer) -> integer {
    let m = x >> (INT_SIZE - 1)
    return (x ^ m) - m
}

// paeth implements the Paeth filter function, as per the PNG specification.
function paeth(a: uint8, b: uint8, c: uint8) -> uint8 {
    let mutable pc = c as integer
    let mutable pa = (b as integer) - pc
    let mutable pb = (a as integer) - pc
    pc = abs(pa + pb)
    pa = abs(pa)
    pb = abs(pb)
    if pa <= pb and pa <= pc {
        return a
    } else if pb <= pc {
        return b
    }
    return c
}

// filter_paeth applies the Paeth filter to the cdat slice.
// cdat is the current row's data, pdat is the previous row's data.
function filter_paeth(mutable cdat: [byte], pdat: [byte], bytes_per_pixel: integer) {
    let mutable a: integer = 0
    let mutable b: integer = 0
    let mutable c: integer = 0
    let mutable pa: integer = 0
    let mutable pb: integer = 0
    let mutable pc: integer = 0
    {
        let mutable i = 0
        while i < bytes_per_pixel {
            (a, c) = (0, 0)
            {
                let mutable j = i
                while j < cdat.length() {
                    b = pdat[j] as integer
                    pa = b - c
                    pb = a - c
                    pc = abs(pa + pb)
                    pa = abs(pa)
                    pb = abs(pb)
                    if pa <= pb and pa <= pc {
                    } else if pb <= pc {
                        a = b
                    } else {
                        a = c
                    }
                    a += cdat[j] as integer
                    a &= 0xff
                    cdat[j] = a as uint8
                    c = b
                    j += bytes_per_pixel
                }
            }
            i += 1
        }
    }
}
