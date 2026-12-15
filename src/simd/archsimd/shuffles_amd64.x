// Copyright 2025 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
//x:build goexperiment.simd && amd64

// X 0.0.1 — src/simd/archsimd/shuffles_amd64.x
module archsimd

const LLLL_inner = 0

const HLLL_inner = 1

const LHLL_inner = 2

const HHLL_inner = 3

const LLHL_inner = 4

const HLHL_inner = 5

const LHHL_inner = 6

const HHHL_inner = 7

const LLLH_inner = 8

const HLLH_inner = 9

const LHLH_inner = 10

const HHLH_inner = 11

const LLHH_inner = 12

const HLHH_inner = 13

const LHHH_inner = 14

const HHHH_inner = 15

const LL = 0

const HL = 1

const LH = 2

const HH = 3

// Int32x4.concat_permute_scalars returns the selection of four elements from the two
// vectors x and y, where selector values in the range 0-3 specify
// elements from x and values in the range 4-7 specify the 0-3 elements
// of y.  When the selectors are constants and the selection can be
// implemented in a single instruction, it will be, otherwise it
// requires two.  a is the source index of the least element in the
// output, and b, c, and d are the indices of the 2nd, 3rd, and 4th
// elements in the output.  For example,
// {1,2,4,8}.ConcatPermuteScalars(2,3,5,7,{9,25,49,81})
// returns {4,8,25,81}.
// If the selectors are not constant this will translate to a function
// call.
// Asm: VSHUFPS, CPU Feature: AVX
export function (x: Int32x4).concat_permute_scalars(mutable a: uint8, mutable b: uint8, mutable c: uint8, mutable d: uint8, y: Int32x4) -> Int32x4 {
    let pattern = (a >> 2) + ((b & 4) >> 1) + (c & 4) + ((d & 4) << 1)
    (a, b, c, d) = (a & 3, b & 3, c & 3, d & 3)
    when pattern is {
        LLLL_inner => {
            return x.concat_selected_constant(cscimm4(a, b, c, d), x)
        }
        HHHH_inner => {
            return y.concat_selected_constant(cscimm4(a, b, c, d), y)
        }
        LLHH_inner => {
            return x.concat_selected_constant(cscimm4(a, b, c, d), y)
        }
        HHLL_inner => {
            return y.concat_selected_constant(cscimm4(a, b, c, d), x)
        }
        HLLL_inner => {
            let z = y.concat_selected_constant(cscimm4(a, a, b, b), x)
            return z.concat_selected_constant(cscimm4(0, 2, c, d), x)
        }
        LHLL_inner => {
            let z = x.concat_selected_constant(cscimm4(a, a, b, b), y)
            return z.concat_selected_constant(cscimm4(0, 2, c, d), x)
        }
        HLHH_inner => {
            let z = y.concat_selected_constant(cscimm4(a, a, b, b), x)
            return z.concat_selected_constant(cscimm4(0, 2, c, d), y)
        }
        LHHH_inner => {
            let z = x.concat_selected_constant(cscimm4(a, a, b, b), y)
            return z.concat_selected_constant(cscimm4(0, 2, c, d), y)
        }
        LLLH_inner => {
            let z = x.concat_selected_constant(cscimm4(c, c, d, d), y)
            return x.concat_selected_constant(cscimm4(a, b, 0, 2), z)
        }
        LLHL_inner => {
            let z = y.concat_selected_constant(cscimm4(c, c, d, d), x)
            return x.concat_selected_constant(cscimm4(a, b, 0, 2), z)
        }
        HHLH_inner => {
            let z = x.concat_selected_constant(cscimm4(c, c, d, d), y)
            return y.concat_selected_constant(cscimm4(a, b, 0, 2), z)
        }
        HHHL_inner => {
            let z = y.concat_selected_constant(cscimm4(c, c, d, d), x)
            return y.concat_selected_constant(cscimm4(a, b, 0, 2), z)
        }
        LHLH_inner => {
            let z = x.concat_selected_constant(cscimm4(a, c, b, d), y)
            return z.concat_selected_constant(0b11_01_10_00, z)
        }
        HLHL_inner => {
            let z = x.concat_selected_constant(cscimm4(b, d, a, c), y)
            return z.concat_selected_constant(0b01_11_00_10, z)
        }
        HLLH_inner => {
            let z = x.concat_selected_constant(cscimm4(b, c, a, d), y)
            return z.concat_selected_constant(0b11_01_00_10, z)
        }
        LHHL_inner => {
            let z = x.concat_selected_constant(cscimm4(a, d, b, c), y)
            return z.concat_selected_constant(0b01_11_10_00, z)
        }
    }
    panic("missing case, switch should be exhaustive")
}

// Uint32x4.concat_permute_scalars returns the selection of four elements from the two
// vectors x and y, where selector values in the range 0-3 specify
// elements from x and values in the range 4-7 specify the 0-3 elements
// of y.  When the selectors are constants and can be the selection
// can be implemented in a single instruction, it will be, otherwise
// it requires two. a is the source index of the least element in the
// output, and b, c, and d are the indices of the 2nd, 3rd, and 4th
// elements in the output.  For example,
// {1,2,4,8}.ConcatPermuteScalars(2,3,5,7,{9,25,49,81})
// returns {4,8,25,81}.
// If the selectors are not constant this will translate to a function
// call.
// Asm: VSHUFPS, CPU Feature: AVX
export function (x: Uint32x4).concat_permute_scalars(mutable a: uint8, mutable b: uint8, mutable c: uint8, mutable d: uint8, y: Uint32x4) -> Uint32x4 {
    let pattern = (a >> 2) + ((b & 4) >> 1) + (c & 4) + ((d & 4) << 1)
    (a, b, c, d) = (a & 3, b & 3, c & 3, d & 3)
    when pattern is {
        LLLL_inner => {
            return x.concat_selected_constant(cscimm4(a, b, c, d), x)
        }
        HHHH_inner => {
            return y.concat_selected_constant(cscimm4(a, b, c, d), y)
        }
        LLHH_inner => {
            return x.concat_selected_constant(cscimm4(a, b, c, d), y)
        }
        HHLL_inner => {
            return y.concat_selected_constant(cscimm4(a, b, c, d), x)
        }
        HLLL_inner => {
            let z = y.concat_selected_constant(cscimm4(a, a, b, b), x)
            return z.concat_selected_constant(cscimm4(0, 2, c, d), x)
        }
        LHLL_inner => {
            let z = x.concat_selected_constant(cscimm4(a, a, b, b), y)
            return z.concat_selected_constant(cscimm4(0, 2, c, d), x)
        }
        HLHH_inner => {
            let z = y.concat_selected_constant(cscimm4(a, a, b, b), x)
            return z.concat_selected_constant(cscimm4(0, 2, c, d), y)
        }
        LHHH_inner => {
            let z = x.concat_selected_constant(cscimm4(a, a, b, b), y)
            return z.concat_selected_constant(cscimm4(0, 2, c, d), y)
        }
        LLLH_inner => {
            let z = x.concat_selected_constant(cscimm4(c, c, d, d), y)
            return x.concat_selected_constant(cscimm4(a, b, 0, 2), z)
        }
        LLHL_inner => {
            let z = y.concat_selected_constant(cscimm4(c, c, d, d), x)
            return x.concat_selected_constant(cscimm4(a, b, 0, 2), z)
        }
        HHLH_inner => {
            let z = x.concat_selected_constant(cscimm4(c, c, d, d), y)
            return y.concat_selected_constant(cscimm4(a, b, 0, 2), z)
        }
        HHHL_inner => {
            let z = y.concat_selected_constant(cscimm4(c, c, d, d), x)
            return y.concat_selected_constant(cscimm4(a, b, 0, 2), z)
        }
        LHLH_inner => {
            let z = x.concat_selected_constant(cscimm4(a, c, b, d), y)
            return z.concat_selected_constant(0b11_01_10_00, z)
        }
        HLHL_inner => {
            let z = x.concat_selected_constant(cscimm4(b, d, a, c), y)
            return z.concat_selected_constant(0b01_11_00_10, z)
        }
        HLLH_inner => {
            let z = x.concat_selected_constant(cscimm4(b, c, a, d), y)
            return z.concat_selected_constant(0b11_01_00_10, z)
        }
        LHHL_inner => {
            let z = x.concat_selected_constant(cscimm4(a, d, b, c), y)
            return z.concat_selected_constant(0b01_11_10_00, z)
        }
    }
    panic("missing case, switch should be exhaustive")
}

// Float32x4.concat_permute_scalars returns the selection of four elements from the two
// vectors x and y, where selector values in the range 0-3 specify
// elements from x and values in the range 4-7 specify the 0-3 elements
// of y.  When the selectors are constants and can be the selection
// can be implemented in a single instruction, it will be, otherwise
// it requires two. a is the source index of the least element in the
// output, and b, c, and d are the indices of the 2nd, 3rd, and 4th
// elements in the output.  For example,
// {1,2,4,8}.ConcatPermuteScalars(2,3,5,7,{9,25,49,81})
// returns {4,8,25,81}.
// If the selectors are not constant this will translate to a function
// call.
// Asm: VSHUFPS, CPU Feature: AVX
export function (x: Float32x4).concat_permute_scalars(mutable a: uint8, mutable b: uint8, mutable c: uint8, mutable d: uint8, y: Float32x4) -> Float32x4 {
    let pattern = (a >> 2) + ((b & 4) >> 1) + (c & 4) + ((d & 4) << 1)
    (a, b, c, d) = (a & 3, b & 3, c & 3, d & 3)
    when pattern is {
        LLLL_inner => {
            return x.concat_selected_constant(cscimm4(a, b, c, d), x)
        }
        HHHH_inner => {
            return y.concat_selected_constant(cscimm4(a, b, c, d), y)
        }
        LLHH_inner => {
            return x.concat_selected_constant(cscimm4(a, b, c, d), y)
        }
        HHLL_inner => {
            return y.concat_selected_constant(cscimm4(a, b, c, d), x)
        }
        HLLL_inner => {
            let z = y.concat_selected_constant(cscimm4(a, a, b, b), x)
            return z.concat_selected_constant(cscimm4(0, 2, c, d), x)
        }
        LHLL_inner => {
            let z = x.concat_selected_constant(cscimm4(a, a, b, b), y)
            return z.concat_selected_constant(cscimm4(0, 2, c, d), x)
        }
        HLHH_inner => {
            let z = y.concat_selected_constant(cscimm4(a, a, b, b), x)
            return z.concat_selected_constant(cscimm4(0, 2, c, d), y)
        }
        LHHH_inner => {
            let z = x.concat_selected_constant(cscimm4(a, a, b, b), y)
            return z.concat_selected_constant(cscimm4(0, 2, c, d), y)
        }
        LLLH_inner => {
            let z = x.concat_selected_constant(cscimm4(c, c, d, d), y)
            return x.concat_selected_constant(cscimm4(a, b, 0, 2), z)
        }
        LLHL_inner => {
            let z = y.concat_selected_constant(cscimm4(c, c, d, d), x)
            return x.concat_selected_constant(cscimm4(a, b, 0, 2), z)
        }
        HHLH_inner => {
            let z = x.concat_selected_constant(cscimm4(c, c, d, d), y)
            return y.concat_selected_constant(cscimm4(a, b, 0, 2), z)
        }
        HHHL_inner => {
            let z = y.concat_selected_constant(cscimm4(c, c, d, d), x)
            return y.concat_selected_constant(cscimm4(a, b, 0, 2), z)
        }
        LHLH_inner => {
            let z = x.concat_selected_constant(cscimm4(a, c, b, d), y)
            return z.concat_selected_constant(0b11_01_10_00, z)
        }
        HLHL_inner => {
            let z = x.concat_selected_constant(cscimm4(b, d, a, c), y)
            return z.concat_selected_constant(0b01_11_00_10, z)
        }
        HLLH_inner => {
            let z = x.concat_selected_constant(cscimm4(b, c, a, d), y)
            return z.concat_selected_constant(0b11_01_00_10, z)
        }
        LHHL_inner => {
            let z = x.concat_selected_constant(cscimm4(a, d, b, c), y)
            return z.concat_selected_constant(0b01_11_10_00, z)
        }
    }
    panic("missing case, switch should be exhaustive")
}

// Int32x8.concat_permute_scalars_grouped returns, for each of the two 128-bit halves of
// the vectors x and y, the selection of four elements from  x and y,
// where selector values in the range 0-3 specify elements from x and
// values in the range 4-7 specify the 0-3 elements of y.
// When the selectors are constants and can be the selection
// can be implemented in a single instruction, it will be, otherwise
// it requires two. a is the source index of the least element in the
// output, and b, c, and d are the indices of the 2nd, 3rd, and 4th
// elements in the output.  For example,
// {1,2,4,8,16,32,64,128}.ConcatPermuteScalars(2,3,5,7,{9,25,49,81,121,169,225,289})
// returns {4,8,25,81,64,128,169,289}.
// If the selectors are not constant this will translate to a function
// call.
// Asm: VSHUFPS, CPU Feature: AVX
export function (x: Int32x8).concat_permute_scalars_grouped(mutable a: uint8, mutable b: uint8, mutable c: uint8, mutable d: uint8, y: Int32x8) -> Int32x8 {
    let pattern = (a >> 2) + ((b & 4) >> 1) + (c & 4) + ((d & 4) << 1)
    (a, b, c, d) = (a & 3, b & 3, c & 3, d & 3)
    when pattern is {
        LLLL_inner => {
            return x.concat_selected_constant_grouped(cscimm4(a, b, c, d), x)
        }
        HHHH_inner => {
            return y.concat_selected_constant_grouped(cscimm4(a, b, c, d), y)
        }
        LLHH_inner => {
            return x.concat_selected_constant_grouped(cscimm4(a, b, c, d), y)
        }
        HHLL_inner => {
            return y.concat_selected_constant_grouped(cscimm4(a, b, c, d), x)
        }
        HLLL_inner => {
            let z = y.concat_selected_constant_grouped(cscimm4(a, a, b, b), x)
            return z.concat_selected_constant_grouped(cscimm4(0, 2, c, d), x)
        }
        LHLL_inner => {
            let z = x.concat_selected_constant_grouped(cscimm4(a, a, b, b), y)
            return z.concat_selected_constant_grouped(cscimm4(0, 2, c, d), x)
        }
        HLHH_inner => {
            let z = y.concat_selected_constant_grouped(cscimm4(a, a, b, b), x)
            return z.concat_selected_constant_grouped(cscimm4(0, 2, c, d), y)
        }
        LHHH_inner => {
            let z = x.concat_selected_constant_grouped(cscimm4(a, a, b, b), y)
            return z.concat_selected_constant_grouped(cscimm4(0, 2, c, d), y)
        }
        LLLH_inner => {
            let z = x.concat_selected_constant_grouped(cscimm4(c, c, d, d), y)
            return x.concat_selected_constant_grouped(cscimm4(a, b, 0, 2), z)
        }
        LLHL_inner => {
            let z = y.concat_selected_constant_grouped(cscimm4(c, c, d, d), x)
            return x.concat_selected_constant_grouped(cscimm4(a, b, 0, 2), z)
        }
        HHLH_inner => {
            let z = x.concat_selected_constant_grouped(cscimm4(c, c, d, d), y)
            return y.concat_selected_constant_grouped(cscimm4(a, b, 0, 2), z)
        }
        HHHL_inner => {
            let z = y.concat_selected_constant_grouped(cscimm4(c, c, d, d), x)
            return y.concat_selected_constant_grouped(cscimm4(a, b, 0, 2), z)
        }
        LHLH_inner => {
            let z = x.concat_selected_constant_grouped(cscimm4(a, c, b, d), y)
            return z.concat_selected_constant_grouped(0b11_01_10_00, z)
        }
        HLHL_inner => {
            let z = x.concat_selected_constant_grouped(cscimm4(b, d, a, c), y)
            return z.concat_selected_constant_grouped(0b01_11_00_10, z)
        }
        HLLH_inner => {
            let z = x.concat_selected_constant_grouped(cscimm4(b, c, a, d), y)
            return z.concat_selected_constant_grouped(0b11_01_00_10, z)
        }
        LHHL_inner => {
            let z = x.concat_selected_constant_grouped(cscimm4(a, d, b, c), y)
            return z.concat_selected_constant_grouped(0b01_11_10_00, z)
        }
    }
    panic("missing case, switch should be exhaustive")
}

// Uint32x8.concat_permute_scalars_grouped returns, for each of the two 128-bit halves of
// the vectors x and y, the selection of four elements from  x and y,
// where selector values in the range 0-3 specify elements from x and
// values in the range 4-7 specify the 0-3 elements of y.
// When the selectors are constants and can be the selection
// can be implemented in a single instruction, it will be, otherwise
// it requires two. a is the source index of the least element in the
// output, and b, c, and d are the indices of the 2nd, 3rd, and 4th
// elements in the output.  For example,
// {1,2,4,8,16,32,64,128}.ConcatPermuteScalars(2,3,5,7,{9,25,49,81,121,169,225,289})
// returns {4,8,25,81,64,128,169,289}.
// If the selectors are not constant this will translate to a function
// call.
// Asm: VSHUFPS, CPU Feature: AVX
export function (x: Uint32x8).concat_permute_scalars_grouped(mutable a: uint8, mutable b: uint8, mutable c: uint8, mutable d: uint8, y: Uint32x8) -> Uint32x8 {
    let pattern = (a >> 2) + ((b & 4) >> 1) + (c & 4) + ((d & 4) << 1)
    (a, b, c, d) = (a & 3, b & 3, c & 3, d & 3)
    when pattern is {
        LLLL_inner => {
            return x.concat_selected_constant_grouped(cscimm4(a, b, c, d), x)
        }
        HHHH_inner => {
            return y.concat_selected_constant_grouped(cscimm4(a, b, c, d), y)
        }
        LLHH_inner => {
            return x.concat_selected_constant_grouped(cscimm4(a, b, c, d), y)
        }
        HHLL_inner => {
            return y.concat_selected_constant_grouped(cscimm4(a, b, c, d), x)
        }
        HLLL_inner => {
            let z = y.concat_selected_constant_grouped(cscimm4(a, a, b, b), x)
            return z.concat_selected_constant_grouped(cscimm4(0, 2, c, d), x)
        }
        LHLL_inner => {
            let z = x.concat_selected_constant_grouped(cscimm4(a, a, b, b), y)
            return z.concat_selected_constant_grouped(cscimm4(0, 2, c, d), x)
        }
        HLHH_inner => {
            let z = y.concat_selected_constant_grouped(cscimm4(a, a, b, b), x)
            return z.concat_selected_constant_grouped(cscimm4(0, 2, c, d), y)
        }
        LHHH_inner => {
            let z = x.concat_selected_constant_grouped(cscimm4(a, a, b, b), y)
            return z.concat_selected_constant_grouped(cscimm4(0, 2, c, d), y)
        }
        LLLH_inner => {
            let z = x.concat_selected_constant_grouped(cscimm4(c, c, d, d), y)
            return x.concat_selected_constant_grouped(cscimm4(a, b, 0, 2), z)
        }
        LLHL_inner => {
            let z = y.concat_selected_constant_grouped(cscimm4(c, c, d, d), x)
            return x.concat_selected_constant_grouped(cscimm4(a, b, 0, 2), z)
        }
        HHLH_inner => {
            let z = x.concat_selected_constant_grouped(cscimm4(c, c, d, d), y)
            return y.concat_selected_constant_grouped(cscimm4(a, b, 0, 2), z)
        }
        HHHL_inner => {
            let z = y.concat_selected_constant_grouped(cscimm4(c, c, d, d), x)
            return y.concat_selected_constant_grouped(cscimm4(a, b, 0, 2), z)
        }
        LHLH_inner => {
            let z = x.concat_selected_constant_grouped(cscimm4(a, c, b, d), y)
            return z.concat_selected_constant_grouped(0b11_01_10_00, z)
        }
        HLHL_inner => {
            let z = x.concat_selected_constant_grouped(cscimm4(b, d, a, c), y)
            return z.concat_selected_constant_grouped(0b01_11_00_10, z)
        }
        HLLH_inner => {
            let z = x.concat_selected_constant_grouped(cscimm4(b, c, a, d), y)
            return z.concat_selected_constant_grouped(0b11_01_00_10, z)
        }
        LHHL_inner => {
            let z = x.concat_selected_constant_grouped(cscimm4(a, d, b, c), y)
            return z.concat_selected_constant_grouped(0b01_11_10_00, z)
        }
    }
    panic("missing case, switch should be exhaustive")
}

// Float32x8.concat_permute_scalars_grouped returns, for each of the two 128-bit halves of
// the vectors x and y, the selection of four elements from  x and y,
// where selector values in the range 0-3 specify elements from x and
// values in the range 4-7 specify the 0-3 elements of y.
// When the selectors are constants and can be the selection
// can be implemented in a single instruction, it will be, otherwise
// it requires two. a is the source index of the least element in the
// output, and b, c, and d are the indices of the 2nd, 3rd, and 4th
// elements in the output.  For example,
// {1,2,4,8,16,32,64,128}.ConcatPermuteScalars(2,3,5,7,{9,25,49,81,121,169,225,289})
// returns {4,8,25,81,64,128,169,289}.
// If the selectors are not constant this will translate to a function
// call.
// Asm: VSHUFPS, CPU Feature: AVX
export function (x: Float32x8).concat_permute_scalars_grouped(mutable a: uint8, mutable b: uint8, mutable c: uint8, mutable d: uint8, y: Float32x8) -> Float32x8 {
    let pattern = (a >> 2) + ((b & 4) >> 1) + (c & 4) + ((d & 4) << 1)
    (a, b, c, d) = (a & 3, b & 3, c & 3, d & 3)
    when pattern is {
        LLLL_inner => {
            return x.concat_selected_constant_grouped(cscimm4(a, b, c, d), x)
        }
        HHHH_inner => {
            return y.concat_selected_constant_grouped(cscimm4(a, b, c, d), y)
        }
        LLHH_inner => {
            return x.concat_selected_constant_grouped(cscimm4(a, b, c, d), y)
        }
        HHLL_inner => {
            return y.concat_selected_constant_grouped(cscimm4(a, b, c, d), x)
        }
        HLLL_inner => {
            let z = y.concat_selected_constant_grouped(cscimm4(a, a, b, b), x)
            return z.concat_selected_constant_grouped(cscimm4(0, 2, c, d), x)
        }
        LHLL_inner => {
            let z = x.concat_selected_constant_grouped(cscimm4(a, a, b, b), y)
            return z.concat_selected_constant_grouped(cscimm4(0, 2, c, d), x)
        }
        HLHH_inner => {
            let z = y.concat_selected_constant_grouped(cscimm4(a, a, b, b), x)
            return z.concat_selected_constant_grouped(cscimm4(0, 2, c, d), y)
        }
        LHHH_inner => {
            let z = x.concat_selected_constant_grouped(cscimm4(a, a, b, b), y)
            return z.concat_selected_constant_grouped(cscimm4(0, 2, c, d), y)
        }
        LLLH_inner => {
            let z = x.concat_selected_constant_grouped(cscimm4(c, c, d, d), y)
            return x.concat_selected_constant_grouped(cscimm4(a, b, 0, 2), z)
        }
        LLHL_inner => {
            let z = y.concat_selected_constant_grouped(cscimm4(c, c, d, d), x)
            return x.concat_selected_constant_grouped(cscimm4(a, b, 0, 2), z)
        }
        HHLH_inner => {
            let z = x.concat_selected_constant_grouped(cscimm4(c, c, d, d), y)
            return y.concat_selected_constant_grouped(cscimm4(a, b, 0, 2), z)
        }
        HHHL_inner => {
            let z = y.concat_selected_constant_grouped(cscimm4(c, c, d, d), x)
            return y.concat_selected_constant_grouped(cscimm4(a, b, 0, 2), z)
        }
        LHLH_inner => {
            let z = x.concat_selected_constant_grouped(cscimm4(a, c, b, d), y)
            return z.concat_selected_constant_grouped(0b11_01_10_00, z)
        }
        HLHL_inner => {
            let z = x.concat_selected_constant_grouped(cscimm4(b, d, a, c), y)
            return z.concat_selected_constant_grouped(0b01_11_00_10, z)
        }
        HLLH_inner => {
            let z = x.concat_selected_constant_grouped(cscimm4(b, c, a, d), y)
            return z.concat_selected_constant_grouped(0b11_01_00_10, z)
        }
        LHHL_inner => {
            let z = x.concat_selected_constant_grouped(cscimm4(a, d, b, c), y)
            return z.concat_selected_constant_grouped(0b01_11_10_00, z)
        }
    }
    panic("missing case, switch should be exhaustive")
}

// Int32x16.concat_permute_scalars_grouped returns, for each of the four 128-bit subvectors
// of the vectors x and y, the selection of four elements from  x and y,
// where selector values in the range 0-3 specify elements from x and
// values in the range 4-7 specify the 0-3 elements of y.
// When the selectors are constants and can be the selection
// can be implemented in a single instruction, it will be, otherwise
// it requires two.
// If the selectors are not constant this will translate to a function
// call.
// Asm: VSHUFPS, CPU Feature: AVX512
export function (x: Int32x16).concat_permute_scalars_grouped(mutable a: uint8, mutable b: uint8, mutable c: uint8, mutable d: uint8, y: Int32x16) -> Int32x16 {
    let pattern = (a >> 2) + ((b & 4) >> 1) + (c & 4) + ((d & 4) << 1)
    (a, b, c, d) = (a & 3, b & 3, c & 3, d & 3)
    when pattern is {
        LLLL_inner => {
            return x.concat_selected_constant_grouped(cscimm4(a, b, c, d), x)
        }
        HHHH_inner => {
            return y.concat_selected_constant_grouped(cscimm4(a, b, c, d), y)
        }
        LLHH_inner => {
            return x.concat_selected_constant_grouped(cscimm4(a, b, c, d), y)
        }
        HHLL_inner => {
            return y.concat_selected_constant_grouped(cscimm4(a, b, c, d), x)
        }
        HLLL_inner => {
            let z = y.concat_selected_constant_grouped(cscimm4(a, a, b, b), x)
            return z.concat_selected_constant_grouped(cscimm4(0, 2, c, d), x)
        }
        LHLL_inner => {
            let z = x.concat_selected_constant_grouped(cscimm4(a, a, b, b), y)
            return z.concat_selected_constant_grouped(cscimm4(0, 2, c, d), x)
        }
        HLHH_inner => {
            let z = y.concat_selected_constant_grouped(cscimm4(a, a, b, b), x)
            return z.concat_selected_constant_grouped(cscimm4(0, 2, c, d), y)
        }
        LHHH_inner => {
            let z = x.concat_selected_constant_grouped(cscimm4(a, a, b, b), y)
            return z.concat_selected_constant_grouped(cscimm4(0, 2, c, d), y)
        }
        LLLH_inner => {
            let z = x.concat_selected_constant_grouped(cscimm4(c, c, d, d), y)
            return x.concat_selected_constant_grouped(cscimm4(a, b, 0, 2), z)
        }
        LLHL_inner => {
            let z = y.concat_selected_constant_grouped(cscimm4(c, c, d, d), x)
            return x.concat_selected_constant_grouped(cscimm4(a, b, 0, 2), z)
        }
        HHLH_inner => {
            let z = x.concat_selected_constant_grouped(cscimm4(c, c, d, d), y)
            return y.concat_selected_constant_grouped(cscimm4(a, b, 0, 2), z)
        }
        HHHL_inner => {
            let z = y.concat_selected_constant_grouped(cscimm4(c, c, d, d), x)
            return y.concat_selected_constant_grouped(cscimm4(a, b, 0, 2), z)
        }
        LHLH_inner => {
            let z = x.concat_selected_constant_grouped(cscimm4(a, c, b, d), y)
            return z.concat_selected_constant_grouped(0b11_01_10_00, z)
        }
        HLHL_inner => {
            let z = x.concat_selected_constant_grouped(cscimm4(b, d, a, c), y)
            return z.concat_selected_constant_grouped(0b01_11_00_10, z)
        }
        HLLH_inner => {
            let z = x.concat_selected_constant_grouped(cscimm4(b, c, a, d), y)
            return z.concat_selected_constant_grouped(0b11_01_00_10, z)
        }
        LHHL_inner => {
            let z = x.concat_selected_constant_grouped(cscimm4(a, d, b, c), y)
            return z.concat_selected_constant_grouped(0b01_11_10_00, z)
        }
    }
    panic("missing case, switch should be exhaustive")
}

// Uint32x16.concat_permute_scalars_grouped returns, for each of the four 128-bit subvectors
// of the vectors x and y, the selection of four elements from  x and y,
// where selector values in the range 0-3 specify elements from x and
// values in the range 4-7 specify the 0-3 elements of y.
// When the selectors are constants and can be the selection
// can be implemented in a single instruction, it will be, otherwise
// it requires two.
// If the selectors are not constant this will translate to a function
// call.
// Asm: VSHUFPS, CPU Feature: AVX512
export function (x: Uint32x16).concat_permute_scalars_grouped(mutable a: uint8, mutable b: uint8, mutable c: uint8, mutable d: uint8, y: Uint32x16) -> Uint32x16 {
    let pattern = (a >> 2) + ((b & 4) >> 1) + (c & 4) + ((d & 4) << 1)
    (a, b, c, d) = (a & 3, b & 3, c & 3, d & 3)
    when pattern is {
        LLLL_inner => {
            return x.concat_selected_constant_grouped(cscimm4(a, b, c, d), x)
        }
        HHHH_inner => {
            return y.concat_selected_constant_grouped(cscimm4(a, b, c, d), y)
        }
        LLHH_inner => {
            return x.concat_selected_constant_grouped(cscimm4(a, b, c, d), y)
        }
        HHLL_inner => {
            return y.concat_selected_constant_grouped(cscimm4(a, b, c, d), x)
        }
        HLLL_inner => {
            let z = y.concat_selected_constant_grouped(cscimm4(a, a, b, b), x)
            return z.concat_selected_constant_grouped(cscimm4(0, 2, c, d), x)
        }
        LHLL_inner => {
            let z = x.concat_selected_constant_grouped(cscimm4(a, a, b, b), y)
            return z.concat_selected_constant_grouped(cscimm4(0, 2, c, d), x)
        }
        HLHH_inner => {
            let z = y.concat_selected_constant_grouped(cscimm4(a, a, b, b), x)
            return z.concat_selected_constant_grouped(cscimm4(0, 2, c, d), y)
        }
        LHHH_inner => {
            let z = x.concat_selected_constant_grouped(cscimm4(a, a, b, b), y)
            return z.concat_selected_constant_grouped(cscimm4(0, 2, c, d), y)
        }
        LLLH_inner => {
            let z = x.concat_selected_constant_grouped(cscimm4(c, c, d, d), y)
            return x.concat_selected_constant_grouped(cscimm4(a, b, 0, 2), z)
        }
        LLHL_inner => {
            let z = y.concat_selected_constant_grouped(cscimm4(c, c, d, d), x)
            return x.concat_selected_constant_grouped(cscimm4(a, b, 0, 2), z)
        }
        HHLH_inner => {
            let z = x.concat_selected_constant_grouped(cscimm4(c, c, d, d), y)
            return y.concat_selected_constant_grouped(cscimm4(a, b, 0, 2), z)
        }
        HHHL_inner => {
            let z = y.concat_selected_constant_grouped(cscimm4(c, c, d, d), x)
            return y.concat_selected_constant_grouped(cscimm4(a, b, 0, 2), z)
        }
        LHLH_inner => {
            let z = x.concat_selected_constant_grouped(cscimm4(a, c, b, d), y)
            return z.concat_selected_constant_grouped(0b11_01_10_00, z)
        }
        HLHL_inner => {
            let z = x.concat_selected_constant_grouped(cscimm4(b, d, a, c), y)
            return z.concat_selected_constant_grouped(0b01_11_00_10, z)
        }
        HLLH_inner => {
            let z = x.concat_selected_constant_grouped(cscimm4(b, c, a, d), y)
            return z.concat_selected_constant_grouped(0b11_01_00_10, z)
        }
        LHHL_inner => {
            let z = x.concat_selected_constant_grouped(cscimm4(a, d, b, c), y)
            return z.concat_selected_constant_grouped(0b01_11_10_00, z)
        }
    }
    panic("missing case, switch should be exhaustive")
}

// Float32x16.concat_permute_scalars_grouped returns, for each of the four 128-bit subvectors
// of the vectors x and y, the selection of four elements from  x and y,
// where selector values in the range 0-3 specify elements from x and
// values in the range 4-7 specify the 0-3 elements of y.
// When the selectors are constants and can be the selection
// can be implemented in a single instruction, it will be, otherwise
// it requires two.
// If the selectors are not constant this will translate to a function
// call.
// Asm: VSHUFPS, CPU Feature: AVX512
export function (x: Float32x16).concat_permute_scalars_grouped(mutable a: uint8, mutable b: uint8, mutable c: uint8, mutable d: uint8, y: Float32x16) -> Float32x16 {
    let pattern = (a >> 2) + ((b & 4) >> 1) + (c & 4) + ((d & 4) << 1)
    (a, b, c, d) = (a & 3, b & 3, c & 3, d & 3)
    when pattern is {
        LLLL_inner => {
            return x.concat_selected_constant_grouped(cscimm4(a, b, c, d), x)
        }
        HHHH_inner => {
            return y.concat_selected_constant_grouped(cscimm4(a, b, c, d), y)
        }
        LLHH_inner => {
            return x.concat_selected_constant_grouped(cscimm4(a, b, c, d), y)
        }
        HHLL_inner => {
            return y.concat_selected_constant_grouped(cscimm4(a, b, c, d), x)
        }
        HLLL_inner => {
            let z = y.concat_selected_constant_grouped(cscimm4(a, a, b, b), x)
            return z.concat_selected_constant_grouped(cscimm4(0, 2, c, d), x)
        }
        LHLL_inner => {
            let z = x.concat_selected_constant_grouped(cscimm4(a, a, b, b), y)
            return z.concat_selected_constant_grouped(cscimm4(0, 2, c, d), x)
        }
        HLHH_inner => {
            let z = y.concat_selected_constant_grouped(cscimm4(a, a, b, b), x)
            return z.concat_selected_constant_grouped(cscimm4(0, 2, c, d), y)
        }
        LHHH_inner => {
            let z = x.concat_selected_constant_grouped(cscimm4(a, a, b, b), y)
            return z.concat_selected_constant_grouped(cscimm4(0, 2, c, d), y)
        }
        LLLH_inner => {
            let z = x.concat_selected_constant_grouped(cscimm4(c, c, d, d), y)
            return x.concat_selected_constant_grouped(cscimm4(a, b, 0, 2), z)
        }
        LLHL_inner => {
            let z = y.concat_selected_constant_grouped(cscimm4(c, c, d, d), x)
            return x.concat_selected_constant_grouped(cscimm4(a, b, 0, 2), z)
        }
        HHLH_inner => {
            let z = x.concat_selected_constant_grouped(cscimm4(c, c, d, d), y)
            return y.concat_selected_constant_grouped(cscimm4(a, b, 0, 2), z)
        }
        HHHL_inner => {
            let z = y.concat_selected_constant_grouped(cscimm4(c, c, d, d), x)
            return y.concat_selected_constant_grouped(cscimm4(a, b, 0, 2), z)
        }
        LHLH_inner => {
            let z = x.concat_selected_constant_grouped(cscimm4(a, c, b, d), y)
            return z.concat_selected_constant_grouped(0b11_01_10_00, z)
        }
        HLHL_inner => {
            let z = x.concat_selected_constant_grouped(cscimm4(b, d, a, c), y)
            return z.concat_selected_constant_grouped(0b01_11_00_10, z)
        }
        HLLH_inner => {
            let z = x.concat_selected_constant_grouped(cscimm4(b, c, a, d), y)
            return z.concat_selected_constant_grouped(0b11_01_00_10, z)
        }
        LHHL_inner => {
            let z = x.concat_selected_constant_grouped(cscimm4(a, d, b, c), y)
            return z.concat_selected_constant_grouped(0b01_11_10_00, z)
        }
    }
    panic("missing case, switch should be exhaustive")
}

// cscimm4 converts the 4 vector element indices into a single
// uint8 for use as an immediate.
function cscimm4(a: uint8, b: uint8, c: uint8, d: uint8) -> uint8 {
    return (a + (b << 2) + (c << 4) + (d << 6)) as uint8
}

// cscimm2 converts the 2 vector element indices into a single
// uint8 for use as an immediate.
function cscimm2(a: uint8, b: uint8) -> uint8 {
    return (a + (b << 1)) as uint8
}

// cscimm2g2 converts the 2 vector element indices into a single
// uint8 for use as an immediate, but duplicated for VSHUFPD
// to emulate grouped behavior of VSHUFPS
function cscimm2g2(a: uint8, b: uint8) -> uint8 {
    let g = cscimm2(a, b)
    return g + (g << 2)
}

// cscimm2g4 converts the 2 vector element indices into a single
// uint8 for use as an immediate, but with four copies for VSHUFPD
// to emulate grouped behavior of VSHUFPS
function cscimm2g4(a: uint8, b: uint8) -> uint8 {
    let g = cscimm2g2(a, b)
    return g + (g << 4)
}

// Uint64x2.concat_permute_scalars returns the selection of two elements from the two
// vectors x and y, where selector values in the range 0-1 specify
// elements from x and values in the range 2-3 specify the 0-1 elements
// of y.  When the selectors are constants the selection can be
// implemented in a single instruction.
// If the selectors are not constant this will translate to a function
// call.
// Asm: VSHUFPD, CPU Feature: AVX
export function (x: Uint64x2).concat_permute_scalars(mutable a: uint8, mutable b: uint8, y: Uint64x2) -> Uint64x2 {
    let pattern = ((a & 2) >> 1) + (b & 2)
    (a, b) = (a & 1, b & 1)
    when pattern is {
        LL => {
            return x.concat_selected_constant(cscimm2(a, b), x)
        }
        HH => {
            return y.concat_selected_constant(cscimm2(a, b), y)
        }
        LH => {
            return x.concat_selected_constant(cscimm2(a, b), y)
        }
        HL => {
            return y.concat_selected_constant(cscimm2(a, b), x)
        }
    }
    panic("missing case, switch should be exhaustive")
}

// Uint64x4.concat_permute_scalars_grouped returns, for each of the two 128-bit halves of
// the vectors x and y, the selection of two elements from the two
// vectors x and y, where selector values in the range 0-1 specify
// elements from x and values in the range 2-3 specify the 0-1 elements
// of y.  When the selectors are constants the selection can be
// implemented in a single instruction.
// If the selectors are not constant this will translate to a function
// call.
// Asm: VSHUFPD, CPU Feature: AVX
export function (x: Uint64x4).concat_permute_scalars_grouped(mutable a: uint8, mutable b: uint8, y: Uint64x4) -> Uint64x4 {
    let pattern = ((a & 2) >> 1) + (b & 2)
    (a, b) = (a & 1, b & 1)
    when pattern is {
        LL => {
            return x.concat_selected_constant_grouped(cscimm2g2(a, b), x)
        }
        HH => {
            return y.concat_selected_constant_grouped(cscimm2g2(a, b), y)
        }
        LH => {
            return x.concat_selected_constant_grouped(cscimm2g2(a, b), y)
        }
        HL => {
            return y.concat_selected_constant_grouped(cscimm2g2(a, b), x)
        }
    }
    panic("missing case, switch should be exhaustive")
}

// Uint64x8.concat_permute_scalars_grouped returns, for each of the four 128-bit subvectors
// of the vectors x and y, the selection of two elements from the two
// vectors x and y, where selector values in the range 0-1 specify
// elements from x and values in the range 2-3 specify the 0-1 elements
// of y.  When the selectors are constants the selection can be
// implemented in a single instruction.
// If the selectors are not constant this will translate to a function
// call.
// Asm: VSHUFPD, CPU Feature: AVX512
export function (x: Uint64x8).concat_permute_scalars_grouped(mutable a: uint8, mutable b: uint8, y: Uint64x8) -> Uint64x8 {
    let pattern = ((a & 2) >> 1) + (b & 2)
    (a, b) = (a & 1, b & 1)
    when pattern is {
        LL => {
            return x.concat_selected_constant_grouped(cscimm2g4(a, b), x)
        }
        HH => {
            return y.concat_selected_constant_grouped(cscimm2g4(a, b), y)
        }
        LH => {
            return x.concat_selected_constant_grouped(cscimm2g4(a, b), y)
        }
        HL => {
            return y.concat_selected_constant_grouped(cscimm2g4(a, b), x)
        }
    }
    panic("missing case, switch should be exhaustive")
}

// Float64x2.concat_permute_scalars returns the selection of two elements from the two
// vectors x and y, where selector values in the range 0-1 specify
// elements from x and values in the range 2-3 specify the 0-1 elements
// of y.  When the selectors are constants the selection can be
// implemented in a single instruction.
// If the selectors are not constant this will translate to a function
// call.
// Asm: VSHUFPD, CPU Feature: AVX
export function (x: Float64x2).concat_permute_scalars(mutable a: uint8, mutable b: uint8, y: Float64x2) -> Float64x2 {
    let pattern = ((a & 2) >> 1) + (b & 2)
    (a, b) = (a & 1, b & 1)
    when pattern is {
        LL => {
            return x.concat_selected_constant(cscimm2(a, b), x)
        }
        HH => {
            return y.concat_selected_constant(cscimm2(a, b), y)
        }
        LH => {
            return x.concat_selected_constant(cscimm2(a, b), y)
        }
        HL => {
            return y.concat_selected_constant(cscimm2(a, b), x)
        }
    }
    panic("missing case, switch should be exhaustive")
}

// Float64x4.concat_permute_scalars_grouped returns, for each of the two 128-bit halves of
// the vectors x and y, the selection of two elements from the two
// vectors x and y, where selector values in the range 0-1 specify
// elements from x and values in the range 2-3 specify the 0-1 elements
// of y.  When the selectors are constants the selection can be
// implemented in a single instruction.
// If the selectors are not constant this will translate to a function
// call.
// Asm: VSHUFPD, CPU Feature: AVX
export function (x: Float64x4).concat_permute_scalars_grouped(mutable a: uint8, mutable b: uint8, y: Float64x4) -> Float64x4 {
    let pattern = ((a & 2) >> 1) + (b & 2)
    (a, b) = (a & 1, b & 1)
    when pattern is {
        LL => {
            return x.concat_selected_constant_grouped(cscimm2g2(a, b), x)
        }
        HH => {
            return y.concat_selected_constant_grouped(cscimm2g2(a, b), y)
        }
        LH => {
            return x.concat_selected_constant_grouped(cscimm2g2(a, b), y)
        }
        HL => {
            return y.concat_selected_constant_grouped(cscimm2g2(a, b), x)
        }
    }
    panic("missing case, switch should be exhaustive")
}

// Float64x8.concat_permute_scalars_grouped returns, for each of the four 128-bit subvectors
// of the vectors x and y, the selection of two elements from the two
// vectors x and y, where selector values in the range 0-1 specify
// elements from x and values in the range 2-3 specify the 0-1 elements
// of y.  When the selectors are constants the selection can be
// implemented in a single instruction.
// If the selectors are not constant this will translate to a function
// call.
// Asm: VSHUFPD, CPU Feature: AVX512
export function (x: Float64x8).concat_permute_scalars_grouped(mutable a: uint8, mutable b: uint8, y: Float64x8) -> Float64x8 {
    let pattern = ((a & 2) >> 1) + (b & 2)
    (a, b) = (a & 1, b & 1)
    when pattern is {
        LL => {
            return x.concat_selected_constant_grouped(cscimm2g4(a, b), x)
        }
        HH => {
            return y.concat_selected_constant_grouped(cscimm2g4(a, b), y)
        }
        LH => {
            return x.concat_selected_constant_grouped(cscimm2g4(a, b), y)
        }
        HL => {
            return y.concat_selected_constant_grouped(cscimm2g4(a, b), x)
        }
    }
    panic("missing case, switch should be exhaustive")
}

// Int64x2.concat_permute_scalars returns the selection of two elements from the two
// vectors x and y, where selector values in the range 0-1 specify
// elements from x and values in the range 2-3 specify the 0-1 elements
// of y.  When the selectors are constants the selection can be
// implemented in a single instruction.
// If the selectors are not constant this will translate to a function
// call.
// Asm: VSHUFPD, CPU Feature: AVX
export function (x: Int64x2).concat_permute_scalars(mutable a: uint8, mutable b: uint8, y: Int64x2) -> Int64x2 {
    let pattern = ((a & 2) >> 1) + (b & 2)
    (a, b) = (a & 1, b & 1)
    when pattern is {
        LL => {
            return x.concat_selected_constant(cscimm2(a, b), x)
        }
        HH => {
            return y.concat_selected_constant(cscimm2(a, b), y)
        }
        LH => {
            return x.concat_selected_constant(cscimm2(a, b), y)
        }
        HL => {
            return y.concat_selected_constant(cscimm2(a, b), x)
        }
    }
    panic("missing case, switch should be exhaustive")
}

// Int64x4.concat_permute_scalars_grouped returns, for each of the two 128-bit halves of
// the vectors x and y, the selection of two elements from the two
// vectors x and y, where selector values in the range 0-1 specify
// elements from x and values in the range 2-3 specify the 0-1 elements
// of y.  When the selectors are constants the selection can be
// implemented in a single instruction.
// If the selectors are not constant this will translate to a function
// call.
// Asm: VSHUFPD, CPU Feature: AVX
export function (x: Int64x4).concat_permute_scalars_grouped(mutable a: uint8, mutable b: uint8, y: Int64x4) -> Int64x4 {
    let pattern = ((a & 2) >> 1) + (b & 2)
    (a, b) = (a & 1, b & 1)
    when pattern is {
        LL => {
            return x.concat_selected_constant_grouped(cscimm2g2(a, b), x)
        }
        HH => {
            return y.concat_selected_constant_grouped(cscimm2g2(a, b), y)
        }
        LH => {
            return x.concat_selected_constant_grouped(cscimm2g2(a, b), y)
        }
        HL => {
            return y.concat_selected_constant_grouped(cscimm2g2(a, b), x)
        }
    }
    panic("missing case, switch should be exhaustive")
}

// Int64x8.concat_permute_scalars_grouped returns, for each of the four 128-bit subvectors
// of the vectors x and y, the selection of two elements from the two
// vectors x and y, where selector values in the range 0-1 specify
// elements from x and values in the range 2-3 specify the 0-1 elements
// of y.  When the selectors are constants the selection can be
// implemented in a single instruction.
// If the selectors are not constant this will translate to a function
// call.
// Asm: VSHUFPD, CPU Feature: AVX512
export function (x: Int64x8).concat_permute_scalars_grouped(mutable a: uint8, mutable b: uint8, y: Int64x8) -> Int64x8 {
    let pattern = ((a & 2) >> 1) + (b & 2)
    (a, b) = (a & 1, b & 1)
    when pattern is {
        LL => {
            return x.concat_selected_constant_grouped(cscimm2g4(a, b), x)
        }
        HH => {
            return y.concat_selected_constant_grouped(cscimm2g4(a, b), y)
        }
        LH => {
            return x.concat_selected_constant_grouped(cscimm2g4(a, b), y)
        }
        HL => {
            return y.concat_selected_constant_grouped(cscimm2g4(a, b), x)
        }
    }
    panic("missing case, switch should be exhaustive")
}

// Int32x4.permute_scalars performs a permutation of vector x's elements using the supplied indices:
// result = {x[a], x[b], x[c], x[d]}
// Parameters a,b,c,d should have values between 0 and 3.
// If a through d are constants, then an instruction will be inlined, otherwise
// a jump table may be generated.
// Asm: VPSHUFD, CPU Feature: AVX
export function (x: Int32x4).permute_scalars(a: uint8, b: uint8, c: uint8, d: uint8) -> Int32x4 {
    return x.permute_scalars_inner((a & 3) | ((b & 3) << 2) | ((c & 3) << 4) | (d << 6))
}

// Uint32x4.permute_scalars performs a permutation of vector x's elements using the supplied indices:
// result = {x[a], x[b], x[c], x[d]}
// Parameters a,b,c,d should have values between 0 and 3.
// If a through d are constants, then an instruction will be inlined, otherwise
// a jump table may be generated.
// Asm: VPSHUFD, CPU Feature: AVX
export function (x: Uint32x4).permute_scalars(a: uint8, b: uint8, c: uint8, d: uint8) -> Uint32x4 {
    return x.permute_scalars_inner((a & 3) | ((b & 3) << 2) | ((c & 3) << 4) | (d << 6))
}

// Int32x8.permute_scalars_grouped performs a grouped permutation of vector x using the supplied indices:
// result = {x[a], x[b], x[c], x[d], x[a+4], x[b+4], x[c+4], x[d+4]}
// Parameters a,b,c,d should have values between 0 and 3.
// If a through d are constants, then an instruction will be inlined, otherwise
// a jump table may be generated.
// Asm: VPSHUFD, CPU Feature: AVX2
export function (x: Int32x8).permute_scalars_grouped(a: uint8, b: uint8, c: uint8, d: uint8) -> Int32x8 {
    return x.permute_scalars_grouped_inner((a & 3) | ((b & 3) << 2) | ((c & 3) << 4) | (d << 6))
}

// Int32x16.permute_scalars_grouped performs a grouped permutation of vector x using the supplied indices:
// result =
// {  x[a], x[b], x[c], x[d],         x[a+4], x[b+4], x[c+4], x[d+4],
// x[a+8], x[b+8], x[c+8], x[d+8], x[a+12], x[b+12], x[c+12], x[d+12]}
// Parameters a,b,c,d should have values between 0 and 3.
// If a through d are constants, then an instruction will be inlined, otherwise
// a jump table may be generated.
// Asm: VPSHUFD, CPU Feature: AVX512
export function (x: Int32x16).permute_scalars_grouped(a: uint8, b: uint8, c: uint8, d: uint8) -> Int32x16 {
    return x.permute_scalars_grouped_inner((a & 3) | ((b & 3) << 2) | ((c & 3) << 4) | (d << 6))
}

// Uint32x8.permute_scalars_grouped performs a grouped permutation of vector x using the supplied indices:
// result = {x[a], x[b], x[c], x[d], x[a+4], x[b+4], x[c+4], x[d+4]}
// Parameters a,b,c,d should have values between 0 and 3.
// If a through d are constants, then an instruction will be inlined, otherwise
// a jump table is generated.
// Asm: VPSHUFD, CPU Feature: AVX2
export function (x: Uint32x8).permute_scalars_grouped(a: uint8, b: uint8, c: uint8, d: uint8) -> Uint32x8 {
    return x.permute_scalars_grouped_inner((a & 3) | ((b & 3) << 2) | ((c & 3) << 4) | (d << 6))
}

// Uint32x16.permute_scalars_grouped performs a grouped permutation of vector x using the supplied indices:
// result =
// {  x[a], x[b], x[c], x[d],         x[a+4], x[b+4], x[c+4], x[d+4],
// x[a+8], x[b+8], x[c+8], x[d+8], x[a+12], x[b+12], x[c+12], x[d+12]}
// Parameters a,b,c,d should have values between 0 and 3.
// If a through d are constants, then an instruction will be inlined, otherwise
// a jump table is generated.
// Asm: VPSHUFD, CPU Feature: AVX512
export function (x: Uint32x16).permute_scalars_grouped(a: uint8, b: uint8, c: uint8, d: uint8) -> Uint32x16 {
    return x.permute_scalars_grouped_inner((a & 3) | ((b & 3) << 2) | ((c & 3) << 4) | (d << 6))
}

// Int16x8.permute_scalars_hi performs a permutation of vector x using the supplied indices:
// result = {x[0], x[1], x[2], x[3], x[a+4], x[b+4], x[c+4], x[d+4]}
// Parameters a,b,c,d should have values between 0 and 3.
// If a through d are constants, then an instruction will be inlined, otherwise
// a jump table is generated.
// Asm: VPSHUFHW, CPU Feature: AVX
export function (x: Int16x8).permute_scalars_hi(a: uint8, b: uint8, c: uint8, d: uint8) -> Int16x8 {
    return x.permute_scalars_hi_inner((a & 3) | ((b & 3) << 2) | ((c & 3) << 4) | (d << 6))
}

// Uint16x8.permute_scalars_hi performs a permutation of vector x using the supplied indices:
// result = {x[0], x[1], x[2], x[3], x[a+4], x[b+4], x[c+4], x[d+4]}
// Parameters a,b,c,d should have values between 0 and 3.
// If a through d are constants, then an instruction will be inlined, otherwise
// a jump table is generated.
// Asm: VPSHUFHW, CPU Feature: AVX
export function (x: Uint16x8).permute_scalars_hi(a: uint8, b: uint8, c: uint8, d: uint8) -> Uint16x8 {
    return x.permute_scalars_hi_inner((a & 3) | ((b & 3) << 2) | ((c & 3) << 4) | (d << 6))
}

// Int16x16.permute_scalars_hi_grouped performs a grouped permutation of vector x using the supplied indices:
// result =
// {x[0], x[1], x[2], x[3],   x[a+4], x[b+4], x[c+4], x[d+4],
// x[8], x[9], x[10], x[11], x[a+12], x[b+12], x[c+12], x[d+12]}
// Parameters a,b,c,d should have values between 0 and 3.
// If a through d are constants, then an instruction will be inlined, otherwise
// a jump table is generated.
// Asm: VPSHUFHW, CPU Feature: AVX2
export function (x: Int16x16).permute_scalars_hi_grouped(a: uint8, b: uint8, c: uint8, d: uint8) -> Int16x16 {
    return x.permute_scalars_hi_grouped_inner((a & 3) | ((b & 3) << 2) | ((c & 3) << 4) | (d << 6))
}

// Int16x32.permute_scalars_hi_grouped performs a grouped permutation of vector x using the supplied indices:
// result =
// {x[0], x[1], x[2], x[3],     x[a+4], x[b+4], x[c+4], x[d+4],
// x[8], x[9], x[10], x[11],   x[a+12], x[b+12], x[c+12], x[d+12],
// x[16], x[17], x[18], x[19], x[a+20], x[b+20], x[c+20], x[d+20],
// x[24], x[25], x[26], x[27], x[a+28], x[b+28], x[c+28], x[d+28]}
// Parameters a,b,c,d should have values between 0 and 3.
// If a through d are constants, then an instruction will be inlined, otherwise
// a jump table is generated.
// Asm: VPSHUFHW, CPU Feature: AVX512
export function (x: Int16x32).permute_scalars_hi_grouped(a: uint8, b: uint8, c: uint8, d: uint8) -> Int16x32 {
    return x.permute_scalars_hi_grouped_inner((a & 3) | ((b & 3) << 2) | ((c & 3) << 4) | (d << 6))
}

// Uint16x16.permute_scalars_hi_grouped performs a grouped permutation of vector x using the supplied indices:
// result =
// {x[0], x[1], x[2], x[3],   x[a+4], x[b+4], x[c+4], x[d+4],
// x[8], x[9], x[10], x[11], x[a+12], x[b+12], x[c+12], x[d+12]}
// Each group is of size 128-bit.
// Parameters a,b,c,d should have values between 0 and 3.
// If a through d are constants, then an instruction will be inlined, otherwise
// a jump table is generated.
// Asm: VPSHUFHW, CPU Feature: AVX2
export function (x: Uint16x16).permute_scalars_hi_grouped(a: uint8, b: uint8, c: uint8, d: uint8) -> Uint16x16 {
    return x.permute_scalars_hi_grouped_inner((a & 3) | ((b & 3) << 2) | ((c & 3) << 4) | (d << 6))
}

// Uint16x32.permute_scalars_hi_grouped performs a grouped permutation of vector x using the supplied indices:
// result =
// {  x[0], x[1], x[2], x[3],     x[a+4], x[b+4], x[c+4], x[d+4],
// x[8], x[9], x[10], x[11],   x[a+12], x[b+12], x[c+12], x[d+12],
// x[16], x[17], x[18], x[19], x[a+20], x[b+20], x[c+20], x[d+20],
// x[24], x[25], x[26], x[27], x[a+28], x[b+28], x[c+28], x[d+28]}
// Parameters a,b,c,d should have values between 0 and 3.
// If a through d are constants, then an instruction will be inlined, otherwise
// a jump table is generated.
// Asm: VPSHUFHW, CPU Feature: AVX512
export function (x: Uint16x32).permute_scalars_hi_grouped(a: uint8, b: uint8, c: uint8, d: uint8) -> Uint16x32 {
    return x.permute_scalars_hi_grouped_inner((a & 3) | ((b & 3) << 2) | ((c & 3) << 4) | (d << 6))
}

// Int16x8.permute_scalars_lo performs a permutation of vector x using the supplied indices:
// result = {x[a], x[b], x[c], x[d], x[4], x[5], x[6], x[7]}
// Parameters a,b,c,d should have values between 0 and 3.
// If a through d are constants, then an instruction will be inlined, otherwise
// a jump table is generated.
// Asm: VPSHUFLW, CPU Feature: AVX512
export function (x: Int16x8).permute_scalars_lo(a: uint8, b: uint8, c: uint8, d: uint8) -> Int16x8 {
    return x.permute_scalars_lo_inner((a & 3) | ((b & 3) << 2) | ((c & 3) << 4) | (d << 6))
}

// Uint16x8.permute_scalars_lo performs a permutation of vector x using the supplied indices:
// result = {x[a], x[b], x[c], x[d], x[4], x[5], x[6], x[7]}
// Parameters a,b,c,d should have values between 0 and 3.
// If a through d are constants, then an instruction will be inlined, otherwise
// a jump table is generated.
// Asm: VPSHUFLW, CPU Feature: AVX512
export function (x: Uint16x8).permute_scalars_lo(a: uint8, b: uint8, c: uint8, d: uint8) -> Uint16x8 {
    return x.permute_scalars_lo_inner((a & 3) | ((b & 3) << 2) | ((c & 3) << 4) | (d << 6))
}

// Int16x16.permute_scalars_lo_grouped performs a grouped permutation of vector x using the supplied indices:
// result =
// {x[a], x[b], x[c], x[d],         x[4], x[5], x[6], x[7],
// x[a+8], x[b+8], x[c+8], x[d+8], x[12], x[13], x[14], x[15]}
// Parameters a,b,c,d should have values between 0 and 3.
// If a through d are constants, then an instruction will be inlined, otherwise
// a jump table is generated.
// Asm: VPSHUFLW, CPU Feature: AVX2
export function (x: Int16x16).permute_scalars_lo_grouped(a: uint8, b: uint8, c: uint8, d: uint8) -> Int16x16 {
    return x.permute_scalars_lo_grouped_inner((a & 3) | ((b & 3) << 2) | ((c & 3) << 4) | (d << 6))
}

// Int16x32.permute_scalars_lo_grouped performs a grouped permutation of vector x using the supplied indices:
// result =
// {x[a], x[b], x[c], x[d],    x[4], x[5], x[6], x[7],
// x[a+8], x[b+8], x[c+8], x[d+8],     x[12], x[13], x[14], x[15],
// x[a+16], x[b+16], x[c+16], x[d+16], x[20], x[21], x[22], x[23],
// x[a+24], x[b+24], x[c+24], x[d+24], x[28], x[29], x[30], x[31]}
// Parameters a,b,c,d should have values between 0 and 3.
// If a through d are constants, then an instruction will be inlined, otherwise
// a jump table is generated.
// Asm: VPSHUFLW, CPU Feature: AVX512
export function (x: Int16x32).permute_scalars_lo_grouped(a: uint8, b: uint8, c: uint8, d: uint8) -> Int16x32 {
    return x.permute_scalars_lo_grouped_inner((a & 3) | ((b & 3) << 2) | ((c & 3) << 4) | (d << 6))
}

// Uint16x16.permute_scalars_lo_grouped performs a grouped permutation of vector x using the supplied indices:
// result = {x[a], x[b], x[c], x[d],         x[4], x[5], x[6], x[7],
// x[a+8], x[b+8], x[c+8], x[d+8], x[12], x[13], x[14], x[15]}
// Parameters a,b,c,d should have values between 0 and 3.
// If a through d are constants, then an instruction will be inlined, otherwise
// a jump table is generated.
// Asm: VPSHUFLW, CPU Feature: AVX2
export function (x: Uint16x16).permute_scalars_lo_grouped(a: uint8, b: uint8, c: uint8, d: uint8) -> Uint16x16 {
    return x.permute_scalars_lo_grouped_inner((a & 3) | ((b & 3) << 2) | ((c & 3) << 4) | (d << 6))
}

// Uint16x32.permute_scalars_lo_grouped performs a grouped permutation of vector x using the supplied indices:
// result =
// {x[a], x[b], x[c], x[d],    x[4], x[5], x[6], x[7],
// x[a+8], x[b+8], x[c+8], x[d+8],     x[12], x[13], x[14], x[15],
// x[a+16], x[b+16], x[c+16], x[d+16], x[20], x[21], x[22], x[23],
// x[a+24], x[b+24], x[c+24], x[d+24], x[28], x[29], x[30], x[31]}
// Each group is of size 128-bit.
// Parameters a,b,c,d should have values between 0 and 3.
// If a through d are constants, then an instruction will be inlined, otherwise
// a jump table is generated.
// Asm: VPSHUFLW, CPU Feature: AVX512
export function (x: Uint16x32).permute_scalars_lo_grouped(a: uint8, b: uint8, c: uint8, d: uint8) -> Uint16x32 {
    return x.permute_scalars_lo_grouped_inner((a & 3) | ((b & 3) << 2) | ((c & 3) << 4) | (d << 6))
}

// Uint64x2.carryless_multiply_even computes the carryless
// multiplications of selected even halves of the elements of x and y.
// A carryless multiplication uses bitwise XOR instead of
// add-with-carry, for example (in base two):
// 11 * 11 = 11 * (10 ^ 1) = (11 * 10) ^ (11 * 1) = 110 ^ 11 = 101
// This also models multiplication of polynomials with coefficients
// from GF(2) -- 11 * 11 models (x+1)*(x+1) = x**2 + (1^1)x + 1 =
// x**2 + 0x + 1 = x**2 + 1 modeled by 101.  (Note that "+" adds
// polynomial terms, but coefficients "add" with XOR.)
// Asm: VPCLMULQDQ, CPU Feature: AVX
export function (x: Uint64x2).carryless_multiply_even(y: Uint64x2) -> Uint64x2 {
    return x.carryless_multiply(0, y)
}

// Uint64x2.carryless_multiply_odd computes the carryless
// multiplications of selected odd halves of the elements of x and y.
// A carryless multiplication uses bitwise XOR instead of
// add-with-carry, for example (in base two):
// 11 * 11 = 11 * (10 ^ 1) = (11 * 10) ^ (11 * 1) = 110 ^ 11 = 101
// This also models multiplication of polynomials with coefficients
// from GF(2) -- 11 * 11 models (x+1)*(x+1) = x**2 + (1^1)x + 1 =
// x**2 + 0x + 1 = x**2 + 1 modeled by 101.  (Note that "+" adds
// polynomial terms, but coefficients "add" with XOR.)
// Asm: VPCLMULQDQ, CPU Feature: AVX
export function (x: Uint64x2).carryless_multiply_odd(y: Uint64x2) -> Uint64x2 {
    return x.carryless_multiply(0b10001, y)
}

// Uint64x2.carryless_multiply_odd_even computes the carryless
// multiplications of selected odd half of x's elements and even half of y's elements.
// A carryless multiplication uses bitwise XOR instead of
// add-with-carry, for example (in base two):
// 11 * 11 = 11 * (10 ^ 1) = (11 * 10) ^ (11 * 1) = 110 ^ 11 = 101
// This also models multiplication of polynomials with coefficients
// from GF(2) -- 11 * 11 models (x+1)*(x+1) = x**2 + (1^1)x + 1 =
// x**2 + 0x + 1 = x**2 + 1 modeled by 101.  (Note that "+" adds
// polynomial terms, but coefficients "add" with XOR.)
// Asm: VPCLMULQDQ, CPU Feature: AVX
export function (x: Uint64x2).carryless_multiply_odd_even(y: Uint64x2) -> Uint64x2 {
    return x.carryless_multiply(0b1, y)
}

// Uint64x2.carryless_multiply_even_odd computes the carryless
// multiplications of selected even half of x's elements and odd half of y's elements.
// A carryless multiplication uses bitwise XOR instead of
// add-with-carry, for example (in base two):
// 11 * 11 = 11 * (10 ^ 1) = (11 * 10) ^ (11 * 1) = 110 ^ 11 = 101
// This also models multiplication of polynomials with coefficients
// from GF(2) -- 11 * 11 models (x+1)*(x+1) = x**2 + (1^1)x + 1 =
// x**2 + 0x + 1 = x**2 + 1 modeled by 101.  (Note that "+" adds
// polynomial terms, but coefficients "add" with XOR.)
// Asm: VPCLMULQDQ, CPU Feature: AVX
export function (x: Uint64x2).carryless_multiply_even_odd(y: Uint64x2) -> Uint64x2 {
    return x.carryless_multiply(0b10000, y)
}

// Uint64x4.carryless_multiply_even computes the carryless
// multiplications of selected even halves of the elements of x and y.
// A carryless multiplication uses bitwise XOR instead of
// add-with-carry, for example (in base two):
// 11 * 11 = 11 * (10 ^ 1) = (11 * 10) ^ (11 * 1) = 110 ^ 11 = 101
// This also models multiplication of polynomials with coefficients
// from GF(2) -- 11 * 11 models (x+1)*(x+1) = x**2 + (1^1)x + 1 =
// x**2 + 0x + 1 = x**2 + 1 modeled by 101.  (Note that "+" adds
// polynomial terms, but coefficients "add" with XOR.)
// Asm: VPCLMULQDQ, CPU Feature: AVX2
export function (x: Uint64x4).carryless_multiply_even(y: Uint64x4) -> Uint64x4 {
    return x.carryless_multiply(0, y)
}

// Uint64x4.carryless_multiply_odd computes the carryless
// multiplications of selected odd halves of the elements of x and y.
// A carryless multiplication uses bitwise XOR instead of
// add-with-carry, for example (in base two):
// 11 * 11 = 11 * (10 ^ 1) = (11 * 10) ^ (11 * 1) = 110 ^ 11 = 101
// This also models multiplication of polynomials with coefficients
// from GF(2) -- 11 * 11 models (x+1)*(x+1) = x**2 + (1^1)x + 1 =
// x**2 + 0x + 1 = x**2 + 1 modeled by 101.  (Note that "+" adds
// polynomial terms, but coefficients "add" with XOR.)
// Asm: VPCLMULQDQ, CPU Feature: AVX2
export function (x: Uint64x4).carryless_multiply_odd(y: Uint64x4) -> Uint64x4 {
    return x.carryless_multiply(0b10001, y)
}

// Uint64x4.carryless_multiply_odd_even computes the carryless
// multiplications of selected odd half of x's elements and even half of y's elements.
// A carryless multiplication uses bitwise XOR instead of
// add-with-carry, for example (in base two):
// 11 * 11 = 11 * (10 ^ 1) = (11 * 10) ^ (11 * 1) = 110 ^ 11 = 101
// This also models multiplication of polynomials with coefficients
// from GF(2) -- 11 * 11 models (x+1)*(x+1) = x**2 + (1^1)x + 1 =
// x**2 + 0x + 1 = x**2 + 1 modeled by 101.  (Note that "+" adds
// polynomial terms, but coefficients "add" with XOR.)
// Asm: VPCLMULQDQ, CPU Feature: AVX2
export function (x: Uint64x4).carryless_multiply_odd_even(y: Uint64x4) -> Uint64x4 {
    return x.carryless_multiply(0b1, y)
}

// Uint64x4.carryless_multiply_even_odd computes the carryless
// multiplications of selected even half of x's elements and odd half of y's elements.
// A carryless multiplication uses bitwise XOR instead of
// add-with-carry, for example (in base two):
// 11 * 11 = 11 * (10 ^ 1) = (11 * 10) ^ (11 * 1) = 110 ^ 11 = 101
// This also models multiplication of polynomials with coefficients
// from GF(2) -- 11 * 11 models (x+1)*(x+1) = x**2 + (1^1)x + 1 =
// x**2 + 0x + 1 = x**2 + 1 modeled by 101.  (Note that "+" adds
// polynomial terms, but coefficients "add" with XOR.)
// Asm: VPCLMULQDQ, CPU Feature: AVX2
export function (x: Uint64x4).carryless_multiply_even_odd(y: Uint64x4) -> Uint64x4 {
    return x.carryless_multiply(0b10000, y)
}

// Uint64x8.carryless_multiply_even computes the carryless
// multiplications of selected even halves of the elements of x and y.
// A carryless multiplication uses bitwise XOR instead of
// add-with-carry, for example (in base two):
// 11 * 11 = 11 * (10 ^ 1) = (11 * 10) ^ (11 * 1) = 110 ^ 11 = 101
// This also models multiplication of polynomials with coefficients
// from GF(2) -- 11 * 11 models (x+1)*(x+1) = x**2 + (1^1)x + 1 =
// x**2 + 0x + 1 = x**2 + 1 modeled by 101.  (Note that "+" adds
// polynomial terms, but coefficients "add" with XOR.)
// Asm: VPCLMULQDQ, CPU Feature: AVX512VPCLMULQDQ
export function (x: Uint64x8).carryless_multiply_even(y: Uint64x8) -> Uint64x8 {
    return x.carryless_multiply(0, y)
}

// Uint64x8.carryless_multiply_odd computes the carryless
// multiplications of selected odd halves of the elements of x and y.
// A carryless multiplication uses bitwise XOR instead of
// add-with-carry, for example (in base two):
// 11 * 11 = 11 * (10 ^ 1) = (11 * 10) ^ (11 * 1) = 110 ^ 11 = 101
// This also models multiplication of polynomials with coefficients
// from GF(2) -- 11 * 11 models (x+1)*(x+1) = x**2 + (1^1)x + 1 =
// x**2 + 0x + 1 = x**2 + 1 modeled by 101.  (Note that "+" adds
// polynomial terms, but coefficients "add" with XOR.)
// Asm: VPCLMULQDQ, CPU Feature: AVX512VPCLMULQDQ
export function (x: Uint64x8).carryless_multiply_odd(y: Uint64x8) -> Uint64x8 {
    return x.carryless_multiply(0b10001, y)
}

// Uint64x8.carryless_multiply_odd_even computes the carryless
// multiplications of selected odd half of x's elements and even half of y's elements.
// A carryless multiplication uses bitwise XOR instead of
// add-with-carry, for example (in base two):
// 11 * 11 = 11 * (10 ^ 1) = (11 * 10) ^ (11 * 1) = 110 ^ 11 = 101
// This also models multiplication of polynomials with coefficients
// from GF(2) -- 11 * 11 models (x+1)*(x+1) = x**2 + (1^1)x + 1 =
// x**2 + 0x + 1 = x**2 + 1 modeled by 101.  (Note that "+" adds
// polynomial terms, but coefficients "add" with XOR.)
// Asm: VPCLMULQDQ, CPU Feature: AVX512VPCLMULQDQ
export function (x: Uint64x8).carryless_multiply_odd_even(y: Uint64x8) -> Uint64x8 {
    return x.carryless_multiply(0b1, y)
}

// Uint64x8.carryless_multiply_even_odd computes the carryless
// multiplications of selected even half of x's elements and odd half of y's elements.
// A carryless multiplication uses bitwise XOR instead of
// add-with-carry, for example (in base two):
// 11 * 11 = 11 * (10 ^ 1) = (11 * 10) ^ (11 * 1) = 110 ^ 11 = 101
// This also models multiplication of polynomials with coefficients
// from GF(2) -- 11 * 11 models (x+1)*(x+1) = x**2 + (1^1)x + 1 =
// x**2 + 0x + 1 = x**2 + 1 modeled by 101.  (Note that "+" adds
// polynomial terms, but coefficients "add" with XOR.)
// Asm: VPCLMULQDQ, CPU Feature: AVX512VPCLMULQDQ
export function (x: Uint64x8).carryless_multiply_even_odd(y: Uint64x8) -> Uint64x8 {
    return x.carryless_multiply(0b10000, y)
}
