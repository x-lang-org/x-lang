// Copyright 2025 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/image/jpeg/dct.go
module jpeg

// dct_box implements a 3-multiply, 3-add rotation+scaling.
// Given x0, x1, k*cos θ, and k*sin θ, dctBox returns the
// rotated and scaled coordinates.
// (It is called dctBox because the rotate+scale operation
// is drawn as a box in Figures 1 and 2 in the paper.)
function dct_box(x0: int32, x1: int32, kcos: int32, ksin: int32) -> (int32, int32) {
    let mutable y0: int32 = 0
    let mutable y1: int32 = 0
    let ksum = kcos * (x0 + x1)
    y0 = ksum + (ksin - kcos) * x1
    y1 = ksum - (kcos + ksin) * x0
    return (y0, y1)
}

// A block is an 8x8 input to a 2D DCT (either the FDCT or IDCT).
// The input is actually only 8x8 uint8 values, and the outputs are 8x8 int16,
// but it is convenient to use int32s for intermediate storage,
// so we define only a single block type of [8*8]int32.
// A 2D DCT is implemented as 1D DCTs over the rows and columns.
// dct_test.go defines a String method for nice printing in tests.
type Block = [int32; BLOCK_SIZE]

const BLOCK_SIZE = 8 * 8

const COS1 = 1130768441178740757

const SIN1 = 224923827593068887

const COS3 = 958619196450722178

const SIN3 = 640528868967736374

const SQRT2 = 1630477228166597777

const SQRT2_COS6 = 623956622067911264

const SQRT2_SIN6 = 1506364539328854985

const SQRT2INV = 815238614083298888

const SQRT2INV_COS6 = 311978311033955632

const SQRT2INV_SIN6 = 753182269664427492

function c(x: uint64, bits: integer) -> int32 {
    return ((x + (1 << (59 - bits))) >> (60 - bits)) as int32
}

// fdct implements the forward DCT.
// Inputs are UQ8.0; outputs are Q13.0.
function fdct(b: &Block) {
    fdct_cols(b)
    fdct_rows(b)
}

// fdct_cols applies the 1D DCT to the columns of b.
// Inputs are UQ8.0 in [0,255] but interpreted as [-128,127].
// Outputs are Q10.18.
function fdct_cols(mutable b: &Block) {
    for i in 0..<8 {
        let mutable x0 = b[0 * 8 + i]
        let mutable x1 = b[1 * 8 + i]
        let mutable x2 = b[2 * 8 + i]
        let mutable x3 = b[3 * 8 + i]
        let mutable x4 = b[4 * 8 + i]
        let mutable x5 = b[5 * 8 + i]
        let mutable x6 = b[6 * 8 + i]
        let mutable x7 = b[7 * 8 + i]
        (x0, x7) = (x0 + x7, x0 - x7)
        (x1, x6) = (x1 + x6, x1 - x6)
        (x2, x5) = (x2 + x5, x2 - x5)
        (x3, x4) = (x3 + x4, x3 - x4)
        (x4, x7) = dct_box(x4, x7, c(COS3, 18), c(SIN3, 18))
        (x5, x6) = dct_box(x5, x6, c(COS1, 18), c(SIN1, 18))
        (x0, x3) = (x0 + x3, x0 - x3)
        (x1, x2) = (x1 + x2, x1 - x2)
        (x2, x3) = dct_box(x2, x3, c(SQRT2_COS6, 18), c(SQRT2_SIN6, 18))
        (x0, x1) = (x0 + x1, x0 - x1)
        b[0 * 8 + i] = (x0 - 128 * 8) << 18
        b[4 * 8 + i] = x1 << 18
        b[2 * 8 + i] = x2
        b[6 * 8 + i] = x3
        (x4, x6) = (x4 + x6, x4 - x6)
        (x7, x5) = (x7 + x5, x7 - x5)
        x5 = (x5 >> 12) * c(SQRT2, 12)
        x6 = (x6 >> 12) * c(SQRT2, 12)
        (x7, x4) = (x7 + x4, x7 - x4)
        b[1 * 8 + i] = x7
        b[3 * 8 + i] = x5
        b[5 * 8 + i] = x6
        b[7 * 8 + i] = x4
    }
}

// fdct_rows applies the 1D DCT to the rows of b.
// Inputs are Q10.18; outputs are Q13.0.
function fdct_rows(b: &Block) {
    for i in 0..<8 {
        let mutable x = b[8 * i..<8 * i + 8].clip()
        let mutable x0 = x[0]
        let mutable x1 = x[1]
        let mutable x2 = x[2]
        let mutable x3 = x[3]
        let mutable x4 = x[4]
        let mutable x5 = x[5]
        let mutable x6 = x[6]
        let mutable x7 = x[7]
        (x0, x7) = (x0 + x7, x0 - x7)
        (x1, x6) = (x1 + x6, x1 - x6)
        (x2, x5) = (x2 + x5, x2 - x5)
        (x3, x4) = (x3 + x4, x3 - x4)
        (x4, x7) = dct_box(x4 >> 14, x7 >> 14, c(COS3, 14), c(SIN3, 14))
        (x5, x6) = dct_box(x5 >> 14, x6 >> 14, c(COS1, 14), c(SIN1, 14))
        (x0, x3) = (x0 + x3, x0 - x3)
        (x1, x2) = (x1 + x2, x1 - x2)
        (x2, x3) = dct_box(x2 >> 14, x3 >> 14, c(SQRT2_COS6, 14), c(SQRT2_SIN6, 14))
        (x0, x1) = (x0 + x1, x0 - x1)
        (x4, x6) = (x4 + x6, x4 - x6)
        (x7, x5) = (x7 + x5, x7 - x5)
        x5 = (x5 >> 14) * c(SQRT2, 14)
        x6 = (x6 >> 14) * c(SQRT2, 14)
        (x7, x4) = (x7 + x4, x7 - x4)
        x0 = (x0 + (1 << 17)) >> 18
        x1 = (x1 + (1 << 17)) >> 18
        x2 = (x2 + (1 << 17)) >> 18
        x3 = (x3 + (1 << 17)) >> 18
        x4 = (x4 + (1 << 17)) >> 18
        x5 = (x5 + (1 << 17)) >> 18
        x6 = (x6 + (1 << 17)) >> 18
        x7 = (x7 + (1 << 17)) >> 18
        x[0] = x0
        x[1] = x7
        x[2] = x2
        x[3] = x5
        x[4] = x1
        x[5] = x6
        x[6] = x3
        x[7] = x4
    }
}

// idct implements the inverse DCT.
// Inputs are UQ8.0; outputs are Q10.3.
function idct(b: &Block) {
    idct_rows(b)
    idct_cols(b)
}

// idct_rows applies the 1D IDCT to the rows of b.
// Inputs are UQ8.0; outputs are Q9.20.
function idct_rows(b: &Block) {
    for i in 0..<8 {
        let mutable x = b[8 * i..<8 * i + 8].clip()
        let mutable x0 = x[0]
        let mutable x7 = x[1]
        let mutable x2 = x[2]
        let mutable x5 = x[3]
        let mutable x1 = x[4]
        let mutable x6 = x[5]
        let mutable x3 = x[6]
        let mutable x4 = x[7]
        x0 <<= 17
        x1 <<= 17
        (x0, x1) = (x0 + x1, x0 - x1)
        (x2, x3) = dct_box(x2, x3, c(SQRT2INV_COS6, 18), -c(SQRT2INV_SIN6, 18))
        (x1, x2) = (x1 + x2, x1 - x2)
        (x0, x3) = (x0 + x3, x0 - x3)
        x4 <<= 7
        x7 <<= 7
        (x7, x4) = (x7 + x4, x7 - x4)
        x6 = x6 * c(SQRT2INV, 8)
        x5 = x5 * c(SQRT2INV, 8)
        (x7, x5) = (x7 + x5, x7 - x5)
        (x4, x6) = (x4 + x6, x4 - x6)
        (x4, x7) = dct_box(x4 >> 2, x7 >> 2, c(COS3, 12), -c(SIN3, 12))
        (x5, x6) = dct_box(x5 >> 2, x6 >> 2, c(COS1, 12), -c(SIN1, 12))
        (x0, x7) = (x0 + x7, x0 - x7)
        (x1, x6) = (x1 + x6, x1 - x6)
        (x2, x5) = (x2 + x5, x2 - x5)
        (x3, x4) = (x3 + x4, x3 - x4)
        x[0] = x0
        x[1] = x1
        x[2] = x2
        x[3] = x3
        x[4] = x4
        x[5] = x5
        x[6] = x6
        x[7] = x7
    }
}

// idct_cols applies the 1D IDCT to the columns of b.
// Inputs are Q9.20.
// Outputs are Q10.3. That is, the result is the IDCT*8.
function idct_cols(mutable b: &Block) {
    for i in 0..<8 {
        let mutable x0 = b[0 * 8 + i]
        let mutable x7 = b[1 * 8 + i]
        let mutable x2 = b[2 * 8 + i]
        let mutable x5 = b[3 * 8 + i]
        let mutable x1 = b[4 * 8 + i]
        let mutable x6 = b[5 * 8 + i]
        let mutable x3 = b[6 * 8 + i]
        let mutable x4 = b[7 * 8 + i]
        x0 += 1 << 19
        (x0, x1) = ((x0 + x1) >> 2, (x0 - x1) >> 2)
        (x2, x3) = dct_box(x2 >> 13, x3 >> 13, c(SQRT2INV_COS6, 12), -c(SQRT2INV_SIN6, 12))
        (x1, x2) = (x1 + x2, x1 - x2)
        (x0, x3) = (x0 + x3, x0 - x3)
        (x7, x4) = (x7 + x4, x7 - x4)
        x5 = (x5 >> 13) * c(SQRT2INV, 14)
        x6 = (x6 >> 13) * c(SQRT2INV, 14)
        (x7, x5) = (x7 + x5, x7 - x5)
        (x4, x6) = (x4 + x6, x4 - x6)
        (x4, x7) = dct_box(x4 >> 14, x7 >> 14, c(COS3, 12), -c(SIN3, 12))
        (x5, x6) = dct_box(x5 >> 14, x6 >> 14, c(COS1, 12), -c(SIN1, 12))
        (x0, x7) = (x0 + x7, x0 - x7)
        (x1, x6) = (x1 + x6, x1 - x6)
        (x2, x5) = (x2 + x5, x2 - x5)
        (x3, x4) = (x3 + x4, x3 - x4)
        x0 >>= 18
        x1 >>= 18
        x2 >>= 18
        x3 >>= 18
        x4 >>= 18
        x5 >>= 18
        x6 >>= 18
        x7 >>= 18
        b[0 * 8 + i] = x0
        b[1 * 8 + i] = x1
        b[2 * 8 + i] = x2
        b[3 * 8 + i] = x3
        b[4 * 8 + i] = x4
        b[5 * 8 + i] = x5
        b[6 * 8 + i] = x6
        b[7 * 8 + i] = x7
    }
}
