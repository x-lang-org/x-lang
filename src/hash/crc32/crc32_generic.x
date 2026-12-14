// Copyright 2011 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// This file contains CRC32 algorithms that are not specific to any architecture
// and don't use hardware acceleration.
//
// The simple (and slow) CRC32 implementation only uses a 256*4 bytes table.
//
// The slicing-by-8 algorithm is a faster implementation that uses a bigger
// table (8*256*4 bytes).

// Translated from go1.27.5 src/hash/crc32/crc32_generic.go
module crc32

import internal.byteorder
import unsafe as _

//go:linkname simple_make_table hash/crc32.simpleMakeTable
// simple_make_table allocates and constructs a Table for the specified
// polynomial. The table is suitable for use with the simple algorithm
// (simpleUpdate).
function simple_make_table(poly: uint32) -> &Table {
    let t = &Table::zero()
    simple_populate_table(poly, t)
    return t
}

//go:linkname simple_populate_table hash/crc32.simplePopulateTable
// simple_populate_table constructs a Table for the specified polynomial, suitable
// for use with simpleUpdate.
function simple_populate_table(poly: uint32, mutable t: &Table) {
    {
        let mutable i = 0
        while i < 256 {
            let mutable crc = i as uint32
            {
                let mutable j = 0
                while j < 8 {
                    if crc & 1 == 1 {
                        crc = (crc >> 1) ^ poly
                    } else {
                        crc >>= 1
                    }
                    j += 1
                }
            }
            t[i] = crc
            i += 1
        }
    }
}

//go:linkname simple_update hash/crc32.simpleUpdate
// simple_update uses the simple algorithm to update the CRC, given a table that
// was previously computed using simpleMakeTable.
function simple_update(mutable crc: uint32, tab: &Table, p: [byte]) -> uint32 {
    crc = ~crc
    for v in p {
        crc = tab[(crc as byte) ^ v] ^ (crc >> 8)
    }
    return ~crc
}

// Use slicing-by-8 when payload >= this value.
const SLICING8_CUTOFF = 16

// Slicing8Table is array of 8 Tables, used by the slicing-by-8 algorithm.
type Slicing8Table = [Table; 8]

//go:linkname slicing_make_table hash/crc32.slicingMakeTable
// slicing_make_table constructs a slicing8Table for the specified polynomial. The
// table is suitable for use with the slicing-by-8 algorithm (slicingUpdate).
function slicing_make_table(poly: uint32) -> &Slicing8Table {
    let mutable t = &Slicing8Table::zero()
    simple_populate_table(poly, &t[0])
    {
        let mutable i = 0
        while i < 256 {
            let mutable crc = t[0][i]
            {
                let mutable j = 1
                while j < 8 {
                    crc = t[0][crc & 0xFF] ^ (crc >> 8)
                    t[j][i] = crc
                    j += 1
                }
            }
            i += 1
        }
    }
    return t
}

//go:linkname slicing_update hash/crc32.slicingUpdate
// slicing_update uses the slicing-by-8 algorithm to update the CRC, given a
// table that was previously computed using slicingMakeTable.
function slicing_update(mutable crc: uint32, mutable tab: &Slicing8Table, mutable p: [byte]) -> uint32 {
    if p.length() >= SLICING8_CUTOFF {
        crc = ~crc
        while p.length() > 8 {
            crc ^= byteorder::le_uint32(p)
            crc = tab[0][p[7]] ^ tab[1][p[6]] ^ tab[2][p[5]] ^ tab[3][p[4]] ^ tab[4][crc >> 24] ^ tab[5][(crc >> 16) & 0xFF] ^ tab[6][(crc >> 8) & 0xFF] ^ tab[7][crc & 0xFF]
            p = p[8..]
        }
        crc = ~crc
    }
    if p.length() == 0 {
        return crc
    }
    return simple_update(crc, &tab[0], p)
}
