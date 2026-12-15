// Copyright 2015 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Tests arithmetic expressions

module main

import math
import runtime
import testing

const Y = 0x0fffFFFF

let mutable g8: int8
let mutable g16: int16
let mutable g32: int32
let mutable g64: int64

//x:noinline
function lsh_nop1(mutable x: uint64) -> uint64 {
    return (((x << 5) >> 2) << 2)
}

//x:noinline
function lsh_nop2(mutable x: uint64) -> uint64 {
    return (((x << 5) >> 2) << 3)
}

//x:noinline
function lsh_nop3(mutable x: uint64) -> uint64 {
    return (((x << 5) >> 2) << 6)
}

//x:noinline
function lsh_not_nop(mutable x: uint64) -> uint64 {
    return (((x << 5) >> 2) << 1)
}

//x:noinline
function rsh_nop1(mutable x: uint64) -> uint64 {
    return (((x >> 5) << 2) >> 2)
}

//x:noinline
function rsh_nop2(mutable x: uint64) -> uint64 {
    return (((x >> 5) << 2) >> 3)
}

//x:noinline
function rsh_nop3(mutable x: uint64) -> uint64 {
    return (((x >> 5) << 2) >> 6)
}

//x:noinline
function rsh_not_nop(mutable x: uint64) -> uint64 {
    return (((x >> 5) << 2) >> 1)
}

function test_shift_removal(mutable t: &testing::T) {
    let mutable all_set = ~(0 as uint64)
    {
        let (mutable want, mutable got) = ((0x7ffffffffffffff as uint64), rsh_nop1(all_set))
        if want != got {
            t.errorf("testShiftRemoval rshNop1 failed, wanted %d got %d", want, got)
        }
    }
    {
        let (mutable want_1, mutable got_1) = ((0x3ffffffffffffff as uint64), rsh_nop2(all_set))
        if want_1 != got_1 {
            t.errorf("testShiftRemoval rshNop2 failed, wanted %d got %d", want_1, got_1)
        }
    }
    {
        let (mutable want_2, mutable got_2) = ((0x7fffffffffffff as uint64), rsh_nop3(all_set))
        if want_2 != got_2 {
            t.errorf("testShiftRemoval rshNop3 failed, wanted %d got %d", want_2, got_2)
        }
    }
    {
        let (mutable want_3, mutable got_3) = ((0xffffffffffffffe as uint64), rsh_not_nop(all_set))
        if want_3 != got_3 {
            t.errorf("testShiftRemoval rshNotNop failed, wanted %d got %d", want_3, got_3)
        }
    }
    {
        let (mutable want_4, mutable got_4) = ((0xffffffffffffffe0 as uint64), lsh_nop1(all_set))
        if want_4 != got_4 {
            t.errorf("testShiftRemoval lshNop1 failed, wanted %d got %d", want_4, got_4)
        }
    }
    {
        let (mutable want_5, mutable got_5) = ((0xffffffffffffffc0 as uint64), lsh_nop2(all_set))
        if want_5 != got_5 {
            t.errorf("testShiftRemoval lshNop2 failed, wanted %d got %d", want_5, got_5)
        }
    }
    {
        let (mutable want_6, mutable got_6) = ((0xfffffffffffffe00 as uint64), lsh_nop3(all_set))
        if want_6 != got_6 {
            t.errorf("testShiftRemoval lshNop3 failed, wanted %d got %d", want_6, got_6)
        }
    }
    {
        let (mutable want_7, mutable got_7) = ((0x7ffffffffffffff0 as uint64), lsh_not_nop(all_set))
        if want_7 != got_7 {
            t.errorf("testShiftRemoval lshNotNop failed, wanted %d got %d", want_7, got_7)
        }
    }
}

//x:noinline
function parse_le64(mutable b_1: [byte]) -> uint64 {
    return (((((((b_1[2] as uint64) | ((b_1[3] as uint64) << 8)) | ((b_1[4] as uint64) << 16)) | ((b_1[5] as uint64) << 24)) | ((b_1[6] as uint64) << 32)) | ((b_1[7] as uint64) << 40)) | ((b_1[8] as uint64) << 48)) | ((b_1[9] as uint64) << 56)
}

//x:noinline
function parse_le32(mutable b_1: [byte]) -> uint32 {
    return (((b_1[2] as uint32) | ((b_1[3] as uint32) << 8)) | ((b_1[4] as uint32) << 16)) | ((b_1[5] as uint32) << 24)
}

//x:noinline
function parse_le16(mutable b_1: [byte]) -> uint16 {
    return (b_1[2] as uint16) | ((b_1[3] as uint16) << 8)
}

// testLoadCombine tests for issue #14694 where load combining didn't respect the pointer offset.
function test_load_combine(mutable t: &testing::T) {
    let mutable test_data = ([byte]) { 0x00, 0x01, 0x02, 0x03, 0x04, 0x05, 0x06, 0x07, 0x08, 0x09 }
    {
        let (mutable want, mutable got) = ((0x0908070605040302 as uint64), parse_le64(test_data))
        if want != got {
            t.errorf("testLoadCombine failed, wanted %d got %d", want, got)
        }
    }
    {
        let (mutable want_1, mutable got_1) = ((0x05040302 as uint32), parse_le32(test_data))
        if want_1 != got_1 {
            t.errorf("testLoadCombine failed, wanted %d got %d", want_1, got_1)
        }
    }
    {
        let (mutable want_2, mutable got_2) = ((0x0302 as uint16), parse_le16(test_data))
        if want_2 != got_2 {
            t.errorf("testLoadCombine failed, wanted %d got %d", want_2, got_2)
        }
    }
}

let load_sym_data = ([byte; 8]) { 0x01, 0x02, 0x03, 0x04, 0x05, 0x06, 0x07, 0x08 }

function test_load_sym_combine(mutable t: &testing::T) {
    let mutable w2 = (0x0201 as uint16)
    let mutable g2 = (load_sym_data[0] as uint16) | ((load_sym_data[1] as uint16) << 8)
    if g2 != w2 {
        t.errorf("testLoadSymCombine failed, wanted %d got %d", w2, g2)
    }
    let mutable w4 = (0x04030201 as uint32)
    let mutable g4 = (((load_sym_data[0] as uint32) | ((load_sym_data[1] as uint32) << 8)) | ((load_sym_data[2] as uint32) << 16)) | ((load_sym_data[3] as uint32) << 24)
    if g4 != w4 {
        t.errorf("testLoadSymCombine failed, wanted %d got %d", w4, g4)
    }
    let mutable w8 = (0x0807060504030201 as uint64)
    let mutable g8_1 = (((((((load_sym_data[0] as uint64) | ((load_sym_data[1] as uint64) << 8)) | ((load_sym_data[2] as uint64) << 16)) | ((load_sym_data[3] as uint64) << 24)) | ((load_sym_data[4] as uint64) << 32)) | ((load_sym_data[5] as uint64) << 40)) | ((load_sym_data[6] as uint64) << 48)) | ((load_sym_data[7] as uint64) << 56)
    if g8_1 != w8 {
        t.errorf("testLoadSymCombine failed, wanted %d got %d", w8, g8_1)
    }
}

//x:noinline
function invalid_add_ssa(mutable x: uint32) -> uint32 {
    return ((((((((((((((((x + Y) + Y) + Y) + Y) + Y) + Y) + Y) + Y) + Y) + Y) + Y) + Y) + Y) + Y) + Y) + Y) + Y
}

//x:noinline
function invalid_sub_ssa(mutable x: uint32) -> uint32 {
    return ((((((((((((((((x - Y) - Y) - Y) - Y) - Y) - Y) - Y) - Y) - Y) - Y) - Y) - Y) - Y) - Y) - Y) - Y) - Y
}

//x:noinline
function invalid_mul_ssa(mutable x: uint32) -> uint32 {
    return ((((((((((((((((x * Y) * Y) * Y) * Y) * Y) * Y) * Y) * Y) * Y) * Y) * Y) * Y) * Y) * Y) * Y) * Y) * Y
}

// testLargeConst tests a situation where larger than 32 bit consts were passed to ADDL
// causing an invalid instruction error.
function test_large_const(mutable t: &testing::T) {
    {
        let (mutable want, mutable got) = ((268435440 as uint32), invalid_add_ssa(1))
        if want != got {
            t.errorf("testLargeConst add failed, wanted %d got %d", want, got)
        }
    }
    {
        let (mutable want_1, mutable got_1) = ((4026531858 as uint32), invalid_sub_ssa(1))
        if want_1 != got_1 {
            t.errorf("testLargeConst sub failed, wanted %d got %d", want_1, got_1)
        }
    }
    {
        let (mutable want_2, mutable got_2) = ((268435455 as uint32), invalid_mul_ssa(1))
        if want_2 != got_2 {
            t.errorf("testLargeConst mul failed, wanted %d got %d", want_2, got_2)
        }
    }
}

// testArithRshConst ensures that "const >> const" right shifts correctly perform
// sign extension on the lhs constant
function test_arith_rsh_const(mutable t: &testing::T) {
    let mutable wantu = (0x4000000000000000 as uint64)
    {
        let mutable got = arith_rshu_const_ssa()
        if got != wantu {
            t.errorf("arithRshuConst failed, wanted %d got %d", wantu, got)
        }
    }
    let mutable wants = ((-0x4000000000000000) as int64)
    {
        let mutable got_1 = arith_rsh_const_ssa()
        if got_1 != wants {
            t.errorf("arithRshConst failed, wanted %d got %d", wants, got_1)
        }
    }
}

//x:noinline
function arith_rshu_const_ssa() -> uint64 {
    let mutable y = (0x8000000000000001 as uint64)
    let mutable z = (1 as uint64)
    return ((y >> z) as uint64)
}

//x:noinline
function arith_rsh_const_ssa() -> int64 {
    let mutable y = ((-0x8000000000000000) as int64)
    let mutable z = (1 as uint64)
    return ((y >> z) as int64)
}

//x:noinline
function arith_const_shift_ssa(mutable x: int64) -> int64 {
    return x >> 100
}

// testArithConstShift tests that right shift by large constants preserve
// the sign of the input.
function test_arith_const_shift(mutable t: &testing::T) {
    let mutable want = ((-1) as int64)
    {
        let mutable got = arith_const_shift_ssa(-1)
        if want != got {
            t.errorf("arithConstShift_ssa(-1) failed, wanted %d got %d", want, got)
        }
    }
    want = 0
    {
        let mutable got_1 = arith_const_shift_ssa(1)
        if want != got_1 {
            t.errorf("arithConstShift_ssa(1) failed, wanted %d got %d", want, got_1)
        }
    }
}

// overflowConstShift64_ssa verifies that constant folding for shift
// doesn't wrap (i.e. x << MAX_INT << 1 doesn't get folded to x << 0).
//
//x:noinline
function overflow_const_shift64_ssa(mutable x: int64) -> int64 {
    return (x << (0xffffffffffffffff as uint64)) << (1 as uint64)
}

//x:noinline
function overflow_const_shift32_ssa(mutable x: int64) -> int32 {
    return ((x as int32) << (0xffffffff as uint32)) << (1 as uint32)
}

//x:noinline
function overflow_const_shift16_ssa(mutable x: int64) -> int16 {
    return ((x as int16) << (0xffff as uint16)) << (1 as uint16)
}

//x:noinline
function overflow_const_shift8_ssa(mutable x: int64) -> int8 {
    return ((x as int8) << (0xff as uint8)) << (1 as uint8)
}

function test_overflow_const_shift(mutable t: &testing::T) {
    let mutable want = (0 as int64)
    {
        let mutable x = ((-127) as int64)
        while x < (127 as int64) {
            let mutable got = overflow_const_shift64_ssa(x)
            if want != got {
                t.errorf("overflowShift64 failed, wanted %d got %d", want, got)
            }
            got = (overflow_const_shift32_ssa(x) as int64)
            if want != got {
                t.errorf("overflowShift32 failed, wanted %d got %d", want, got)
            }
            got = (overflow_const_shift16_ssa(x) as int64)
            if want != got {
                t.errorf("overflowShift16 failed, wanted %d got %d", want, got)
            }
            got = (overflow_const_shift8_ssa(x) as int64)
            if want != got {
                t.errorf("overflowShift8 failed, wanted %d got %d", want, got)
            }
            x += 1
        }
    }
}

//x:noinline
function rsh64x64_const_overflow8(mutable x: int8) -> int64 {
    return (x as int64) >> 9
}

//x:noinline
function rsh64x64_const_overflow16(mutable x: int16) -> int64 {
    return (x as int64) >> 17
}

//x:noinline
function rsh64x64_const_overflow32(mutable x: int32) -> int64 {
    return (x as int64) >> 33
}

function test_arith_right_shift_const_overflow(mutable t: &testing::T) {
    let mutable all_set = ((-1) as int64)
    {
        let (mutable got, mutable want) = (rsh64x64_const_overflow8(0x7f), (0 as int64))
        if got != want {
            t.errorf("rsh64x64ConstOverflow8 failed: got %v, want %v", got, want)
        }
    }
    {
        let (mutable got_1, mutable want_1) = (rsh64x64_const_overflow16(0x7fff), (0 as int64))
        if got_1 != want_1 {
            t.errorf("rsh64x64ConstOverflow16 failed: got %v, want %v", got_1, want_1)
        }
    }
    {
        let (mutable got_2, mutable want_2) = (rsh64x64_const_overflow32(0x7ffffff), (0 as int64))
        if got_2 != want_2 {
            t.errorf("rsh64x64ConstOverflow32 failed: got %v, want %v", got_2, want_2)
        }
    }
    {
        let (mutable got_3, mutable want_3) = (rsh64x64_const_overflow8(((-1) as int8)), all_set)
        if got_3 != want_3 {
            t.errorf("rsh64x64ConstOverflow8 failed: got %v, want %v", got_3, want_3)
        }
    }
    {
        let (mutable got_4, mutable want_4) = (rsh64x64_const_overflow16(((-1) as int16)), all_set)
        if got_4 != want_4 {
            t.errorf("rsh64x64ConstOverflow16 failed: got %v, want %v", got_4, want_4)
        }
    }
    {
        let (mutable got_5, mutable want_5) = (rsh64x64_const_overflow32(((-1) as int32)), all_set)
        if got_5 != want_5 {
            t.errorf("rsh64x64ConstOverflow32 failed: got %v, want %v", got_5, want_5)
        }
    }
}

//x:noinline
function rsh64_ux64_const_overflow8(mutable x: uint8) -> uint64 {
    return (x as uint64) >> 9
}

//x:noinline
function rsh64_ux64_const_overflow16(mutable x: uint16) -> uint64 {
    return (x as uint64) >> 17
}

//x:noinline
function rsh64_ux64_const_overflow32(mutable x: uint32) -> uint64 {
    return (x as uint64) >> 33
}

function test_right_shift_const_overflow(mutable t: &testing::T) {
    {
        let (mutable got, mutable want) = (rsh64_ux64_const_overflow8(0xff), (0 as uint64))
        if got != want {
            t.errorf("rsh64Ux64ConstOverflow8 failed: got %v, want %v", got, want)
        }
    }
    {
        let (mutable got_1, mutable want_1) = (rsh64_ux64_const_overflow16(0xffff), (0 as uint64))
        if got_1 != want_1 {
            t.errorf("rsh64Ux64ConstOverflow16 failed: got %v, want %v", got_1, want_1)
        }
    }
    {
        let (mutable got_2, mutable want_2) = (rsh64_ux64_const_overflow32(0xffffffff), (0 as uint64))
        if got_2 != want_2 {
            t.errorf("rsh64Ux64ConstOverflow32 failed: got %v, want %v", got_2, want_2)
        }
    }
}

// test64BitConstMult tests that rewrite rules don't fold 64 bit constants
// into multiply instructions.
function test64_bit_const_mult(mutable t: &testing::T) {
    let mutable want = (103079215109 as int64)
    {
        let mutable got = test64_bit_const_mult_ssa(1, 2)
        if want != got {
            t.errorf("test64BitConstMult failed, wanted %d got %d", want, got)
        }
    }
}

//x:noinline
function test64_bit_const_mult_ssa(mutable a_1: int64, mutable b_1: int64) -> int64 {
    return (34359738369 * a_1) + (b_1 * 34359738370)
}

// test64BitConstAdd tests that rewrite rules don't fold 64 bit constants
// into add instructions.
function test64_bit_const_add(mutable t: &testing::T) {
    let mutable want = (3567671782835376650 as int64)
    {
        let mutable got = test64_bit_const_add_ssa(1, 2)
        if want != got {
            t.errorf("test64BitConstAdd failed, wanted %d got %d", want, got)
        }
    }
}

//x:noinline
function test64_bit_const_add_ssa(mutable a_1: int64, mutable b_1: int64) -> int64 {
    return ((a_1 + 575815584948629622) + b_1) + 2991856197886747025
}

// testRegallocCVSpill tests that regalloc spills a value whose last use is the
// current value.
function test_regalloc_cv_spill(mutable t: &testing::T) {
    let mutable want = ((-9) as int8)
    {
        let mutable got = test_regalloc_cv_spill_ssa(1, 2, 3, 4)
        if want != got {
            t.errorf("testRegallocCVSpill failed, wanted %d got %d", want, got)
        }
    }
}

//x:noinline
function test_regalloc_cv_spill_ssa(mutable a_1: int8, mutable b_1: int8, mutable c: int8, mutable d: int8) -> int8 {
    return ((a_1 + -32) + b_1) + (((63 * c) * -87) * d)
}

function test_bitwise_logic(mutable t: &testing::T) {
    let (mutable a_1, mutable b_1) = ((57623283 as uint32), (1314713839 as uint32))
    {
        let (mutable want, mutable got) = ((38551779 as uint32), test_bitwise_and_ssa(a_1, b_1))
        if want != got {
            t.errorf("testBitwiseAnd failed, wanted %d got %d", want, got)
        }
    }
    {
        let (mutable want_1, mutable got_1) = ((1333785343 as uint32), test_bitwise_or_ssa(a_1, b_1))
        if want_1 != got_1 {
            t.errorf("testBitwiseOr failed, wanted %d got %d", want_1, got_1)
        }
    }
    {
        let (mutable want_2, mutable got_2) = ((1295233564 as uint32), test_bitwise_xor_ssa(a_1, b_1))
        if want_2 != got_2 {
            t.errorf("testBitwiseXor failed, wanted %d got %d", want_2, got_2)
        }
    }
    {
        let (mutable want_3, mutable got_3) = ((832 as int32), test_bitwise_lsh_ssa(13, 4, 2))
        if want_3 != got_3 {
            t.errorf("testBitwiseLsh failed, wanted %d got %d", want_3, got_3)
        }
    }
    {
        let (mutable want_4, mutable got_4) = ((0 as int32), test_bitwise_lsh_ssa(13, 25, 15))
        if want_4 != got_4 {
            t.errorf("testBitwiseLsh failed, wanted %d got %d", want_4, got_4)
        }
    }
    {
        let (mutable want_5, mutable got_5) = ((0 as int32), test_bitwise_lsh_ssa(-13, 25, 15))
        if want_5 != got_5 {
            t.errorf("testBitwiseLsh failed, wanted %d got %d", want_5, got_5)
        }
    }
    {
        let (mutable want_6, mutable got_6) = (((-13) as int32), test_bitwise_rsh_ssa(-832, 4, 2))
        if want_6 != got_6 {
            t.errorf("testBitwiseRsh failed, wanted %d got %d", want_6, got_6)
        }
    }
    {
        let (mutable want_7, mutable got_7) = ((0 as int32), test_bitwise_rsh_ssa(13, 25, 15))
        if want_7 != got_7 {
            t.errorf("testBitwiseRsh failed, wanted %d got %d", want_7, got_7)
        }
    }
    {
        let (mutable want_8, mutable got_8) = (((-1) as int32), test_bitwise_rsh_ssa(-13, 25, 15))
        if want_8 != got_8 {
            t.errorf("testBitwiseRsh failed, wanted %d got %d", want_8, got_8)
        }
    }
    {
        let (mutable want_9, mutable got_9) = ((0x3ffffff as uint32), test_bitwise_rshu_ssa(0xffffffff, 4, 2))
        if want_9 != got_9 {
            t.errorf("testBitwiseRshU failed, wanted %d got %d", want_9, got_9)
        }
    }
    {
        let (mutable want_10, mutable got_10) = ((0 as uint32), test_bitwise_rshu_ssa(13, 25, 15))
        if want_10 != got_10 {
            t.errorf("testBitwiseRshU failed, wanted %d got %d", want_10, got_10)
        }
    }
    {
        let (mutable want_11, mutable got_11) = ((0 as uint32), test_bitwise_rshu_ssa(0x8aaaaaaa, 25, 15))
        if want_11 != got_11 {
            t.errorf("testBitwiseRshU failed, wanted %d got %d", want_11, got_11)
        }
    }
}

//x:noinline
function test_bitwise_and_ssa(mutable a_1: uint32, mutable b_1: uint32) -> uint32 {
    return a_1 & b_1
}

//x:noinline
function test_bitwise_or_ssa(mutable a_1: uint32, mutable b_1: uint32) -> uint32 {
    return a_1 | b_1
}

//x:noinline
function test_bitwise_xor_ssa(mutable a_1: uint32, mutable b_1: uint32) -> uint32 {
    return a_1 ^ b_1
}

//x:noinline
function test_bitwise_lsh_ssa(mutable a_1: int32, mutable b_1: uint32, mutable c: uint32) -> int32 {
    return (a_1 << b_1) << c
}

//x:noinline
function test_bitwise_rsh_ssa(mutable a_1: int32, mutable b_1: uint32, mutable c: uint32) -> int32 {
    return (a_1 >> b_1) >> c
}

//x:noinline
function test_bitwise_rshu_ssa(mutable a_1: uint32, mutable b_1: uint32, mutable c: uint32) -> uint32 {
    return (a_1 >> b_1) >> c
}

//x:noinline
function or_lt_ssa(mutable x: integer) -> boolean {
    let mutable y = x - x
    return (x | 2) < y
}

// test riscv64 SLTI rules
function test_set_if_less_than(mutable t: &testing::T) {
    {
        let (mutable want, mutable got) = (true, or_lt_ssa(-7))
        if got != want {
            t.errorf("orLt_ssa(-7) = %t want %t", got, want)
        }
    }
}

//x:noinline
function test_shift_cx_ssa() -> integer {
    let mutable v1 = (3 as uint8)
    let mutable v4 = (((((((((v1 * v1) ^ v1) | v1) - v1) - (v1 & v1)) ^ ((3 + 2) as uint8)) + ((v1 * 1) >> 0)) - v1) | 1) | (v1 << ((((2 * 3) | 0) - (0 * 0)) ^ 1))
    let mutable v5 = (((((v4 >> ((3 - 0) - (3 as uint))) | v1) | v1) + v1) ^ ((v4 << ((0 + 1) | (3 & 1))) << (((((1 as uint64) << 0) * 2) * 0) << 0))) ^ v1
    let mutable v6 = (((((((((((v5 ^ ((v1 + v1) * v1)) | v1) | (((((((v1 * v1) >> (v1 & v1)) >> ((((1 as uint) << 0) * (3 as uint)) >> 1)) * v1) << 2) * v1) << v1)) - (v1 >> 2)) | (v4 - v1)) ^ v1) + v1) ^ (v1 >> 1)) | v1) + v1) - v1) ^ v1
    let mutable v7 = (v6 & v5) << 0
    v1 += 1
    let mutable v11 = (((((((((((((((((2 & 1) ^ 0) + 3) | ((((0 ^ 0) as integer) << 1) >> ((1 * 0) * 3))) ^ (0 * 0)) ^ (((3 & 0) * 3) & 3)) ^ (3 * 3)) ^ 1) ^ ((2 as integer) << (2 * 3))) + 2) | 2) | 2) ^ 2) + 1) | 3) | 0) ^ ((1 as integer) >> 1)) ^ 2
    v7 -= 1
    return ((((((((2 * 1) as uint64) << (3 - 2)) << ((3 >> v7) as uint)) - 2) as integer) & v11) | v11) - ((((2 as integer) << 0) >> (2 - 1)) * ((((v11 * 0) & v11) << 1) << ((2 as uint8) + v4)))
}

function test_shift_cx(mutable t: &testing::T) {
    let mutable want = 141
    {
        let mutable got = test_shift_cx_ssa()
        if want != got {
            t.errorf("testShiftCX failed, wanted %d got %d", want, got)
        }
    }
}

// testSubqToNegq ensures that the SUBQ -> NEGQ translation works correctly.
function test_subq_to_negq(mutable t: &testing::T) {
    let mutable want = ((-318294940372190156) as int64)
    {
        let mutable got = test_subq_to_negq_ssa(1, 2, 3, 4, 5, 6, 7, 8, 9, 1, 2)
        if want != got {
            t.errorf("testSubqToNegq failed, wanted %d got %d", want, got)
        }
    }
}

//x:noinline
function test_subq_to_negq_ssa(mutable a_1: int64, mutable b_1: int64, mutable c: int64, mutable d: int64, mutable e: int64, mutable f: int64, mutable g_1: int64, mutable h_1: int64, mutable i: int64, mutable j: int64, mutable k: int64) -> int64 {
    return (((((((a_1 + 8207351403619448057) - b_1) - 1779494519303207690) + ((c * 8810076340510052032) * d)) - 4465874067674546219) - (e * 4361839741470334295)) - f) + ((8688847565426072650 * g_1) * 8065564729145417479)
}

function test_ocom(mutable t: &testing::T) {
    let (mutable want1, mutable want2) = ((0x55555555 as int32), ((-0x55555556) as int32))
    {
        let (mutable got1, mutable got2) = test_ocom_ssa(0x55555555, 0x55555555)
        if (want1 != got1) or (want2 != got2) {
            t.errorf("testOcom failed, wanted %d and %d got %d and %d", want1, want2, got1, got2)
        }
    }
}

//x:noinline
function test_ocom_ssa(mutable a_1: int32, mutable b_1: int32) -> (int32, int32) {
    return (~~~~a_1, ~~~~~b_1)
}

function lrot1_ssa(mutable w: uint8, mutable x: uint16, mutable y: uint32, mutable z: uint64) -> (uint8, uint16, uint32, uint64) {
    let mutable a_1: uint8 = 0
    let mutable b_1: uint16 = 0
    let mutable c: uint32 = 0
    let mutable d: uint64 = 0
    a_1 = (w << 5) | (w >> 3)
    b_1 = (x << 13) | (x >> 3)
    c = (y << 29) | (y >> 3)
    d = (z << 61) | (z >> 3)
    return (a_1, b_1, c, d)
}

//x:noinline
function lrot2_ssa(mutable w: uint32, mutable n: uint32) -> uint32 {
    return (w << n) | (w >> (32 - n))
}

//x:noinline
function lrot3_ssa(mutable w: uint32) -> uint32 {
    return (w << 32) | (w >> (32 - 32))
}

function test_lrot(mutable t: &testing::T) {
    let (mutable wanta, mutable wantb, mutable wantc, mutable wantd) = ((0xe1 as uint8), (0xe001 as uint16), (0xe0000001 as uint32), (0xe000000000000001 as uint64))
    let (mutable a_1, mutable b_1, mutable c, mutable d) = lrot1_ssa(0xf, 0xf, 0xf, 0xf)
    if (((a_1 != wanta) or (b_1 != wantb)) or (c != wantc)) or (d != wantd) {
        t.errorf("lrot1_ssa(0xf, 0xf, 0xf, 0xf)=%d %d %d %d, got %d %d %d %d", wanta, wantb, wantc, wantd, a_1, b_1, c, d)
    }
    let mutable x = lrot2_ssa(0xb0000001, 32)
    let mutable wantx = (0xb0000001 as uint32)
    if x != wantx {
        t.errorf("lrot2_ssa(0xb0000001, 32)=%d, got %d", wantx, x)
    }
    x = lrot3_ssa(0xb0000001)
    if x != wantx {
        t.errorf("lrot3_ssa(0xb0000001)=%d, got %d", wantx, x)
    }
}

//x:noinline
function sub1_ssa() -> uint64 {
    let mutable v1 = (3 as uint64)
    return (v1 * v1) - ((v1 & v1) & v1)
}

//x:noinline
function sub2_ssa() -> uint8 {
    let mutable v1 = (0 as uint8)
    let mutable v3 = (((((((v1 + v1) + v1) ^ v1) | 3) + v1) ^ v1) | v1) ^ v1
    v1 -= 1
    return (v1 ^ (v1 * v1)) - v3
}

function test_sub_const(mutable t: &testing::T) {
    let mutable x1 = sub1_ssa()
    let mutable want1 = (6 as uint64)
    if x1 != want1 {
        t.errorf("sub1_ssa()=%d, got %d", want1, x1)
    }
    let mutable x2 = sub2_ssa()
    let mutable want2 = (251 as uint8)
    if x2 != want2 {
        t.errorf("sub2_ssa()=%d, got %d", want2, x2)
    }
}

//x:noinline
function or_phi_ssa(mutable a_1: boolean, mutable x: integer) -> integer {
    let mutable v = 0
    if a_1 {
        v = -1
    } else {
        v = -1
    }
    return x | v
}

function test_or_phi(mutable t: &testing::T) {
    {
        let (mutable want, mutable got) = (-1, or_phi_ssa(true, 4))
        if got != want {
            t.errorf("orPhi_ssa(true, 4)=%d, want %d", got, want)
        }
    }
    {
        let (mutable want_1, mutable got_1) = (-1, or_phi_ssa(false, 0))
        if got_1 != want_1 {
            t.errorf("orPhi_ssa(false, 0)=%d, want %d", got_1, want_1)
        }
    }
}

//x:noinline
function addshift_ll_ssa(mutable a_1: uint32, mutable b_1: uint32) -> uint32 {
    return a_1 + (b_1 << 3)
}

//x:noinline
function subshift_ll_ssa(mutable a_1: uint32, mutable b_1: uint32) -> uint32 {
    return a_1 - (b_1 << 3)
}

//x:noinline
function rsbshift_ll_ssa(mutable a_1: uint32, mutable b_1: uint32) -> uint32 {
    return (a_1 << 3) - b_1
}

//x:noinline
function andshift_ll_ssa(mutable a_1: uint32, mutable b_1: uint32) -> uint32 {
    return a_1 & (b_1 << 3)
}

//x:noinline
function orshift_ll_ssa(mutable a_1: uint32, mutable b_1: uint32) -> uint32 {
    return a_1 | (b_1 << 3)
}

//x:noinline
function xorshift_ll_ssa(mutable a_1: uint32, mutable b_1: uint32) -> uint32 {
    return a_1 ^ (b_1 << 3)
}

//x:noinline
function bicshift_ll_ssa(mutable a_1: uint32, mutable b_1: uint32) -> uint32 {
    return a_1 & ~(b_1 << 3)
}

//x:noinline
function notshift_ll_ssa(mutable a_1: uint32) -> uint32 {
    return ~(a_1 << 3)
}

//x:noinline
function addshift_rl_ssa(mutable a_1: uint32, mutable b_1: uint32) -> uint32 {
    return a_1 + (b_1 >> 3)
}

//x:noinline
function subshift_rl_ssa(mutable a_1: uint32, mutable b_1: uint32) -> uint32 {
    return a_1 - (b_1 >> 3)
}

//x:noinline
function rsbshift_rl_ssa(mutable a_1: uint32, mutable b_1: uint32) -> uint32 {
    return (a_1 >> 3) - b_1
}

//x:noinline
function andshift_rl_ssa(mutable a_1: uint32, mutable b_1: uint32) -> uint32 {
    return a_1 & (b_1 >> 3)
}

//x:noinline
function orshift_rl_ssa(mutable a_1: uint32, mutable b_1: uint32) -> uint32 {
    return a_1 | (b_1 >> 3)
}

//x:noinline
function xorshift_rl_ssa(mutable a_1: uint32, mutable b_1: uint32) -> uint32 {
    return a_1 ^ (b_1 >> 3)
}

//x:noinline
function bicshift_rl_ssa(mutable a_1: uint32, mutable b_1: uint32) -> uint32 {
    return a_1 & ~(b_1 >> 3)
}

//x:noinline
function notshift_rl_ssa(mutable a_1: uint32) -> uint32 {
    return ~(a_1 >> 3)
}

//x:noinline
function addshift_ra_ssa(mutable a_1: int32, mutable b_1: int32) -> int32 {
    return a_1 + (b_1 >> 3)
}

//x:noinline
function subshift_ra_ssa(mutable a_1: int32, mutable b_1: int32) -> int32 {
    return a_1 - (b_1 >> 3)
}

//x:noinline
function rsbshift_ra_ssa(mutable a_1: int32, mutable b_1: int32) -> int32 {
    return (a_1 >> 3) - b_1
}

//x:noinline
function andshift_ra_ssa(mutable a_1: int32, mutable b_1: int32) -> int32 {
    return a_1 & (b_1 >> 3)
}

//x:noinline
function orshift_ra_ssa(mutable a_1: int32, mutable b_1: int32) -> int32 {
    return a_1 | (b_1 >> 3)
}

//x:noinline
function xorshift_ra_ssa(mutable a_1: int32, mutable b_1: int32) -> int32 {
    return a_1 ^ (b_1 >> 3)
}

//x:noinline
function bicshift_ra_ssa(mutable a_1: int32, mutable b_1: int32) -> int32 {
    return a_1 & ~(b_1 >> 3)
}

//x:noinline
function notshift_ra_ssa(mutable a_1: int32) -> int32 {
    return ~(a_1 >> 3)
}

//x:noinline
function addshiftl_lreg_ssa(mutable a_1: uint32, mutable b_1: uint32, mutable s_1: uint8) -> uint32 {
    return a_1 + (b_1 << s_1)
}

//x:noinline
function subshiftl_lreg_ssa(mutable a_1: uint32, mutable b_1: uint32, mutable s_1: uint8) -> uint32 {
    return a_1 - (b_1 << s_1)
}

//x:noinline
function rsbshiftl_lreg_ssa(mutable a_1: uint32, mutable b_1: uint32, mutable s_1: uint8) -> uint32 {
    return (a_1 << s_1) - b_1
}

//x:noinline
function andshiftl_lreg_ssa(mutable a_1: uint32, mutable b_1: uint32, mutable s_1: uint8) -> uint32 {
    return a_1 & (b_1 << s_1)
}

//x:noinline
function orshiftl_lreg_ssa(mutable a_1: uint32, mutable b_1: uint32, mutable s_1: uint8) -> uint32 {
    return a_1 | (b_1 << s_1)
}

//x:noinline
function xorshiftl_lreg_ssa(mutable a_1: uint32, mutable b_1: uint32, mutable s_1: uint8) -> uint32 {
    return a_1 ^ (b_1 << s_1)
}

//x:noinline
function bicshiftl_lreg_ssa(mutable a_1: uint32, mutable b_1: uint32, mutable s_1: uint8) -> uint32 {
    return a_1 & ~(b_1 << s_1)
}

//x:noinline
function notshiftl_lreg_ssa(mutable a_1: uint32, mutable s_1: uint8) -> uint32 {
    return ~(a_1 << s_1)
}

//x:noinline
function addshiftr_lreg_ssa(mutable a_1: uint32, mutable b_1: uint32, mutable s_1: uint8) -> uint32 {
    return a_1 + (b_1 >> s_1)
}

//x:noinline
function subshiftr_lreg_ssa(mutable a_1: uint32, mutable b_1: uint32, mutable s_1: uint8) -> uint32 {
    return a_1 - (b_1 >> s_1)
}

//x:noinline
function rsbshiftr_lreg_ssa(mutable a_1: uint32, mutable b_1: uint32, mutable s_1: uint8) -> uint32 {
    return (a_1 >> s_1) - b_1
}

//x:noinline
function andshiftr_lreg_ssa(mutable a_1: uint32, mutable b_1: uint32, mutable s_1: uint8) -> uint32 {
    return a_1 & (b_1 >> s_1)
}

//x:noinline
function orshiftr_lreg_ssa(mutable a_1: uint32, mutable b_1: uint32, mutable s_1: uint8) -> uint32 {
    return a_1 | (b_1 >> s_1)
}

//x:noinline
function xorshiftr_lreg_ssa(mutable a_1: uint32, mutable b_1: uint32, mutable s_1: uint8) -> uint32 {
    return a_1 ^ (b_1 >> s_1)
}

//x:noinline
function bicshiftr_lreg_ssa(mutable a_1: uint32, mutable b_1: uint32, mutable s_1: uint8) -> uint32 {
    return a_1 & ~(b_1 >> s_1)
}

//x:noinline
function notshiftr_lreg_ssa(mutable a_1: uint32, mutable s_1: uint8) -> uint32 {
    return ~(a_1 >> s_1)
}

//x:noinline
function addshiftr_areg_ssa(mutable a_1: int32, mutable b_1: int32, mutable s_1: uint8) -> int32 {
    return a_1 + (b_1 >> s_1)
}

//x:noinline
function subshiftr_areg_ssa(mutable a_1: int32, mutable b_1: int32, mutable s_1: uint8) -> int32 {
    return a_1 - (b_1 >> s_1)
}

//x:noinline
function rsbshiftr_areg_ssa(mutable a_1: int32, mutable b_1: int32, mutable s_1: uint8) -> int32 {
    return (a_1 >> s_1) - b_1
}

//x:noinline
function andshiftr_areg_ssa(mutable a_1: int32, mutable b_1: int32, mutable s_1: uint8) -> int32 {
    return a_1 & (b_1 >> s_1)
}

//x:noinline
function orshiftr_areg_ssa(mutable a_1: int32, mutable b_1: int32, mutable s_1: uint8) -> int32 {
    return a_1 | (b_1 >> s_1)
}

//x:noinline
function xorshiftr_areg_ssa(mutable a_1: int32, mutable b_1: int32, mutable s_1: uint8) -> int32 {
    return a_1 ^ (b_1 >> s_1)
}

//x:noinline
function bicshiftr_areg_ssa(mutable a_1: int32, mutable b_1: int32, mutable s_1: uint8) -> int32 {
    return a_1 & ~(b_1 >> s_1)
}

//x:noinline
function notshiftr_areg_ssa(mutable a_1: int32, mutable s_1: uint8) -> int32 {
    return ~(a_1 >> s_1)
}

// test ARM shifted ops
function test_shifted_ops(mutable t: &testing::T) {
    let (mutable a_1, mutable b_1) = ((10 as uint32), (42 as uint32))
    {
        let (mutable want, mutable got) = (a_1 + (b_1 << 3), addshift_ll_ssa(a_1, b_1))
        if got != want {
            t.errorf("addshiftLL_ssa(10, 42) = %d want %d", got, want)
        }
    }
    {
        let (mutable want_1, mutable got_1) = (a_1 - (b_1 << 3), subshift_ll_ssa(a_1, b_1))
        if got_1 != want_1 {
            t.errorf("subshiftLL_ssa(10, 42) = %d want %d", got_1, want_1)
        }
    }
    {
        let (mutable want_2, mutable got_2) = ((a_1 << 3) - b_1, rsbshift_ll_ssa(a_1, b_1))
        if got_2 != want_2 {
            t.errorf("rsbshiftLL_ssa(10, 42) = %d want %d", got_2, want_2)
        }
    }
    {
        let (mutable want_3, mutable got_3) = (a_1 & (b_1 << 3), andshift_ll_ssa(a_1, b_1))
        if got_3 != want_3 {
            t.errorf("andshiftLL_ssa(10, 42) = %d want %d", got_3, want_3)
        }
    }
    {
        let (mutable want_4, mutable got_4) = (a_1 | (b_1 << 3), orshift_ll_ssa(a_1, b_1))
        if got_4 != want_4 {
            t.errorf("orshiftLL_ssa(10, 42) = %d want %d", got_4, want_4)
        }
    }
    {
        let (mutable want_5, mutable got_5) = (a_1 ^ (b_1 << 3), xorshift_ll_ssa(a_1, b_1))
        if got_5 != want_5 {
            t.errorf("xorshiftLL_ssa(10, 42) = %d want %d", got_5, want_5)
        }
    }
    {
        let (mutable want_6, mutable got_6) = (a_1 & ~(b_1 << 3), bicshift_ll_ssa(a_1, b_1))
        if got_6 != want_6 {
            t.errorf("bicshiftLL_ssa(10, 42) = %d want %d", got_6, want_6)
        }
    }
    {
        let (mutable want_7, mutable got_7) = (~(a_1 << 3), notshift_ll_ssa(a_1))
        if got_7 != want_7 {
            t.errorf("notshiftLL_ssa(10) = %d want %d", got_7, want_7)
        }
    }
    {
        let (mutable want_8, mutable got_8) = (a_1 + (b_1 >> 3), addshift_rl_ssa(a_1, b_1))
        if got_8 != want_8 {
            t.errorf("addshiftRL_ssa(10, 42) = %d want %d", got_8, want_8)
        }
    }
    {
        let (mutable want_9, mutable got_9) = (a_1 - (b_1 >> 3), subshift_rl_ssa(a_1, b_1))
        if got_9 != want_9 {
            t.errorf("subshiftRL_ssa(10, 42) = %d want %d", got_9, want_9)
        }
    }
    {
        let (mutable want_10, mutable got_10) = ((a_1 >> 3) - b_1, rsbshift_rl_ssa(a_1, b_1))
        if got_10 != want_10 {
            t.errorf("rsbshiftRL_ssa(10, 42) = %d want %d", got_10, want_10)
        }
    }
    {
        let (mutable want_11, mutable got_11) = (a_1 & (b_1 >> 3), andshift_rl_ssa(a_1, b_1))
        if got_11 != want_11 {
            t.errorf("andshiftRL_ssa(10, 42) = %d want %d", got_11, want_11)
        }
    }
    {
        let (mutable want_12, mutable got_12) = (a_1 | (b_1 >> 3), orshift_rl_ssa(a_1, b_1))
        if got_12 != want_12 {
            t.errorf("orshiftRL_ssa(10, 42) = %d want %d", got_12, want_12)
        }
    }
    {
        let (mutable want_13, mutable got_13) = (a_1 ^ (b_1 >> 3), xorshift_rl_ssa(a_1, b_1))
        if got_13 != want_13 {
            t.errorf("xorshiftRL_ssa(10, 42) = %d want %d", got_13, want_13)
        }
    }
    {
        let (mutable want_14, mutable got_14) = (a_1 & ~(b_1 >> 3), bicshift_rl_ssa(a_1, b_1))
        if got_14 != want_14 {
            t.errorf("bicshiftRL_ssa(10, 42) = %d want %d", got_14, want_14)
        }
    }
    {
        let (mutable want_15, mutable got_15) = (~(a_1 >> 3), notshift_rl_ssa(a_1))
        if got_15 != want_15 {
            t.errorf("notshiftRL_ssa(10) = %d want %d", got_15, want_15)
        }
    }
    let (mutable c, mutable d) = ((10 as int32), ((-42) as int32))
    {
        let (mutable want_16, mutable got_16) = (c + (d >> 3), addshift_ra_ssa(c, d))
        if got_16 != want_16 {
            t.errorf("addshiftRA_ssa(10, -42) = %d want %d", got_16, want_16)
        }
    }
    {
        let (mutable want_17, mutable got_17) = (c - (d >> 3), subshift_ra_ssa(c, d))
        if got_17 != want_17 {
            t.errorf("subshiftRA_ssa(10, -42) = %d want %d", got_17, want_17)
        }
    }
    {
        let (mutable want_18, mutable got_18) = ((c >> 3) - d, rsbshift_ra_ssa(c, d))
        if got_18 != want_18 {
            t.errorf("rsbshiftRA_ssa(10, -42) = %d want %d", got_18, want_18)
        }
    }
    {
        let (mutable want_19, mutable got_19) = (c & (d >> 3), andshift_ra_ssa(c, d))
        if got_19 != want_19 {
            t.errorf("andshiftRA_ssa(10, -42) = %d want %d", got_19, want_19)
        }
    }
    {
        let (mutable want_20, mutable got_20) = (c | (d >> 3), orshift_ra_ssa(c, d))
        if got_20 != want_20 {
            t.errorf("orshiftRA_ssa(10, -42) = %d want %d", got_20, want_20)
        }
    }
    {
        let (mutable want_21, mutable got_21) = (c ^ (d >> 3), xorshift_ra_ssa(c, d))
        if got_21 != want_21 {
            t.errorf("xorshiftRA_ssa(10, -42) = %d want %d", got_21, want_21)
        }
    }
    {
        let (mutable want_22, mutable got_22) = (c & ~(d >> 3), bicshift_ra_ssa(c, d))
        if got_22 != want_22 {
            t.errorf("bicshiftRA_ssa(10, -42) = %d want %d", got_22, want_22)
        }
    }
    {
        let (mutable want_23, mutable got_23) = (~(d >> 3), notshift_ra_ssa(d))
        if got_23 != want_23 {
            t.errorf("notshiftRA_ssa(-42) = %d want %d", got_23, want_23)
        }
    }
    let mutable s_1 = (3 as uint8)
    {
        let (mutable want_24, mutable got_24) = (a_1 + (b_1 << s_1), addshiftl_lreg_ssa(a_1, b_1, s_1))
        if got_24 != want_24 {
            t.errorf("addshiftLLreg_ssa(10, 42, 3) = %d want %d", got_24, want_24)
        }
    }
    {
        let (mutable want_25, mutable got_25) = (a_1 - (b_1 << s_1), subshiftl_lreg_ssa(a_1, b_1, s_1))
        if got_25 != want_25 {
            t.errorf("subshiftLLreg_ssa(10, 42, 3) = %d want %d", got_25, want_25)
        }
    }
    {
        let (mutable want_26, mutable got_26) = ((a_1 << s_1) - b_1, rsbshiftl_lreg_ssa(a_1, b_1, s_1))
        if got_26 != want_26 {
            t.errorf("rsbshiftLLreg_ssa(10, 42, 3) = %d want %d", got_26, want_26)
        }
    }
    {
        let (mutable want_27, mutable got_27) = (a_1 & (b_1 << s_1), andshiftl_lreg_ssa(a_1, b_1, s_1))
        if got_27 != want_27 {
            t.errorf("andshiftLLreg_ssa(10, 42, 3) = %d want %d", got_27, want_27)
        }
    }
    {
        let (mutable want_28, mutable got_28) = (a_1 | (b_1 << s_1), orshiftl_lreg_ssa(a_1, b_1, s_1))
        if got_28 != want_28 {
            t.errorf("orshiftLLreg_ssa(10, 42, 3) = %d want %d", got_28, want_28)
        }
    }
    {
        let (mutable want_29, mutable got_29) = (a_1 ^ (b_1 << s_1), xorshiftl_lreg_ssa(a_1, b_1, s_1))
        if got_29 != want_29 {
            t.errorf("xorshiftLLreg_ssa(10, 42, 3) = %d want %d", got_29, want_29)
        }
    }
    {
        let (mutable want_30, mutable got_30) = (a_1 & ~(b_1 << s_1), bicshiftl_lreg_ssa(a_1, b_1, s_1))
        if got_30 != want_30 {
            t.errorf("bicshiftLLreg_ssa(10, 42, 3) = %d want %d", got_30, want_30)
        }
    }
    {
        let (mutable want_31, mutable got_31) = (~(a_1 << s_1), notshiftl_lreg_ssa(a_1, s_1))
        if got_31 != want_31 {
            t.errorf("notshiftLLreg_ssa(10) = %d want %d", got_31, want_31)
        }
    }
    {
        let (mutable want_32, mutable got_32) = (a_1 + (b_1 >> s_1), addshiftr_lreg_ssa(a_1, b_1, s_1))
        if got_32 != want_32 {
            t.errorf("addshiftRLreg_ssa(10, 42, 3) = %d want %d", got_32, want_32)
        }
    }
    {
        let (mutable want_33, mutable got_33) = (a_1 - (b_1 >> s_1), subshiftr_lreg_ssa(a_1, b_1, s_1))
        if got_33 != want_33 {
            t.errorf("subshiftRLreg_ssa(10, 42, 3) = %d want %d", got_33, want_33)
        }
    }
    {
        let (mutable want_34, mutable got_34) = ((a_1 >> s_1) - b_1, rsbshiftr_lreg_ssa(a_1, b_1, s_1))
        if got_34 != want_34 {
            t.errorf("rsbshiftRLreg_ssa(10, 42, 3) = %d want %d", got_34, want_34)
        }
    }
    {
        let (mutable want_35, mutable got_35) = (a_1 & (b_1 >> s_1), andshiftr_lreg_ssa(a_1, b_1, s_1))
        if got_35 != want_35 {
            t.errorf("andshiftRLreg_ssa(10, 42, 3) = %d want %d", got_35, want_35)
        }
    }
    {
        let (mutable want_36, mutable got_36) = (a_1 | (b_1 >> s_1), orshiftr_lreg_ssa(a_1, b_1, s_1))
        if got_36 != want_36 {
            t.errorf("orshiftRLreg_ssa(10, 42, 3) = %d want %d", got_36, want_36)
        }
    }
    {
        let (mutable want_37, mutable got_37) = (a_1 ^ (b_1 >> s_1), xorshiftr_lreg_ssa(a_1, b_1, s_1))
        if got_37 != want_37 {
            t.errorf("xorshiftRLreg_ssa(10, 42, 3) = %d want %d", got_37, want_37)
        }
    }
    {
        let (mutable want_38, mutable got_38) = (a_1 & ~(b_1 >> s_1), bicshiftr_lreg_ssa(a_1, b_1, s_1))
        if got_38 != want_38 {
            t.errorf("bicshiftRLreg_ssa(10, 42, 3) = %d want %d", got_38, want_38)
        }
    }
    {
        let (mutable want_39, mutable got_39) = (~(a_1 >> s_1), notshiftr_lreg_ssa(a_1, s_1))
        if got_39 != want_39 {
            t.errorf("notshiftRLreg_ssa(10) = %d want %d", got_39, want_39)
        }
    }
    {
        let (mutable want_40, mutable got_40) = (c + (d >> s_1), addshiftr_areg_ssa(c, d, s_1))
        if got_40 != want_40 {
            t.errorf("addshiftRAreg_ssa(10, -42, 3) = %d want %d", got_40, want_40)
        }
    }
    {
        let (mutable want_41, mutable got_41) = (c - (d >> s_1), subshiftr_areg_ssa(c, d, s_1))
        if got_41 != want_41 {
            t.errorf("subshiftRAreg_ssa(10, -42, 3) = %d want %d", got_41, want_41)
        }
    }
    {
        let (mutable want_42, mutable got_42) = ((c >> s_1) - d, rsbshiftr_areg_ssa(c, d, s_1))
        if got_42 != want_42 {
            t.errorf("rsbshiftRAreg_ssa(10, -42, 3) = %d want %d", got_42, want_42)
        }
    }
    {
        let (mutable want_43, mutable got_43) = (c & (d >> s_1), andshiftr_areg_ssa(c, d, s_1))
        if got_43 != want_43 {
            t.errorf("andshiftRAreg_ssa(10, -42, 3) = %d want %d", got_43, want_43)
        }
    }
    {
        let (mutable want_44, mutable got_44) = (c | (d >> s_1), orshiftr_areg_ssa(c, d, s_1))
        if got_44 != want_44 {
            t.errorf("orshiftRAreg_ssa(10, -42, 3) = %d want %d", got_44, want_44)
        }
    }
    {
        let (mutable want_45, mutable got_45) = (c ^ (d >> s_1), xorshiftr_areg_ssa(c, d, s_1))
        if got_45 != want_45 {
            t.errorf("xorshiftRAreg_ssa(10, -42, 3) = %d want %d", got_45, want_45)
        }
    }
    {
        let (mutable want_46, mutable got_46) = (c & ~(d >> s_1), bicshiftr_areg_ssa(c, d, s_1))
        if got_46 != want_46 {
            t.errorf("bicshiftRAreg_ssa(10, -42, 3) = %d want %d", got_46, want_46)
        }
    }
    {
        let (mutable want_47, mutable got_47) = (~(d >> s_1), notshiftr_areg_ssa(d, s_1))
        if got_47 != want_47 {
            t.errorf("notshiftRAreg_ssa(-42, 3) = %d want %d", got_47, want_47)
        }
    }
}

// TestArithmetic tests that both backends have the same result for arithmetic expressions.
export function test_arithmetic(mutable t: &testing::T) {
    test64_bit_const_mult(t)
    test64_bit_const_add(t)
    test_regalloc_cv_spill(t)
    test_subq_to_negq(t)
    test_bitwise_logic(t)
    test_set_if_less_than(t)
    test_ocom(t)
    test_lrot(t)
    test_shift_cx(t)
    test_sub_const(t)
    test_overflow_const_shift(t)
    test_arith_right_shift_const_overflow(t)
    test_right_shift_const_overflow(t)
    test_arith_const_shift(t)
    test_arith_rsh_const(t)
    test_large_const(t)
    test_load_combine(t)
    test_load_sym_combine(t)
    test_shift_removal(t)
    test_shifted_ops(t)
    test_div_fix_up(t)
    test_divisible_signed_pow2(t)
    test_divisibility(t)
}

// testDivFixUp ensures that signed division fix-ups are being generated.
function test_div_fix_up(mutable t: &testing::T) {
    defer function() {
        {
            let mutable r = recover()
            if r != nil {
                t.error("testDivFixUp failed")
                {
                    let (mutable e, mutable ok) = try_as<runtime::ErrorValue>(r)
                    if ok {
                        t.logf("%v\n", e.error())
                    }
                }
            }
        }
    }()
    let mutable w: int8 = -128
    let mutable x: int16 = -32768
    let mutable y: int32 = -2147483648
    let mutable z: int64 = -9223372036854775808
    {
        let mutable i = -5
        while i < 0 {
            g8 = w / (i as int8)
            g16 = x / (i as int16)
            g32 = y / (i as int32)
            g64 = z / (i as int64)
            g8 = w % (i as int8)
            g16 = x % (i as int16)
            g32 = y % (i as int32)
            g64 = z % (i as int64)
            i += 1
        }
    }
}

//x:noinline
function divisible_int8_2to1(mutable x: int8) -> boolean {
    return (x % (1 << 1)) == 0
}

//x:noinline
function divisible_int8_2to2(mutable x: int8) -> boolean {
    return (x % (1 << 2)) == 0
}

//x:noinline
function divisible_int8_2to3(mutable x: int8) -> boolean {
    return (x % (1 << 3)) == 0
}

//x:noinline
function divisible_int8_2to4(mutable x: int8) -> boolean {
    return (x % (1 << 4)) == 0
}

//x:noinline
function divisible_int8_2to5(mutable x: int8) -> boolean {
    return (x % (1 << 5)) == 0
}

//x:noinline
function divisible_int8_2to6(mutable x: int8) -> boolean {
    return (x % (1 << 6)) == 0
}

//x:noinline
function divisible_int16_2to1(mutable x: int16) -> boolean {
    return (x % (1 << 1)) == 0
}

//x:noinline
function divisible_int16_2to2(mutable x: int16) -> boolean {
    return (x % (1 << 2)) == 0
}

//x:noinline
function divisible_int16_2to3(mutable x: int16) -> boolean {
    return (x % (1 << 3)) == 0
}

//x:noinline
function divisible_int16_2to4(mutable x: int16) -> boolean {
    return (x % (1 << 4)) == 0
}

//x:noinline
function divisible_int16_2to5(mutable x: int16) -> boolean {
    return (x % (1 << 5)) == 0
}

//x:noinline
function divisible_int16_2to6(mutable x: int16) -> boolean {
    return (x % (1 << 6)) == 0
}

//x:noinline
function divisible_int16_2to7(mutable x: int16) -> boolean {
    return (x % (1 << 7)) == 0
}

//x:noinline
function divisible_int16_2to8(mutable x: int16) -> boolean {
    return (x % (1 << 8)) == 0
}

//x:noinline
function divisible_int16_2to9(mutable x: int16) -> boolean {
    return (x % (1 << 9)) == 0
}

//x:noinline
function divisible_int16_2to10(mutable x: int16) -> boolean {
    return (x % (1 << 10)) == 0
}

//x:noinline
function divisible_int16_2to11(mutable x: int16) -> boolean {
    return (x % (1 << 11)) == 0
}

//x:noinline
function divisible_int16_2to12(mutable x: int16) -> boolean {
    return (x % (1 << 12)) == 0
}

//x:noinline
function divisible_int16_2to13(mutable x: int16) -> boolean {
    return (x % (1 << 13)) == 0
}

//x:noinline
function divisible_int16_2to14(mutable x: int16) -> boolean {
    return (x % (1 << 14)) == 0
}

//x:noinline
function divisible_int32_2to4(mutable x: int32) -> boolean {
    return (x % (1 << 4)) == 0
}

//x:noinline
function divisible_int32_2to15(mutable x: int32) -> boolean {
    return (x % (1 << 15)) == 0
}

//x:noinline
function divisible_int32_2to26(mutable x: int32) -> boolean {
    return (x % (1 << 26)) == 0
}

//x:noinline
function divisible_int64_2to4(mutable x: int64) -> boolean {
    return (x % (1 << 4)) == 0
}

//x:noinline
function divisible_int64_2to15(mutable x: int64) -> boolean {
    return (x % (1 << 15)) == 0
}

//x:noinline
function divisible_int64_2to26(mutable x: int64) -> boolean {
    return (x % (1 << 26)) == 0
}

//x:noinline
function divisible_int64_2to34(mutable x: int64) -> boolean {
    return (x % (1 << 34)) == 0
}

//x:noinline
function divisible_int64_2to48(mutable x: int64) -> boolean {
    return (x % (1 << 48)) == 0
}

//x:noinline
function divisible_int64_2to57(mutable x: int64) -> boolean {
    return (x % (1 << 57)) == 0
}

// testDivisibleSignedPow2 confirms that x%(1<<k)==0 is rewritten correctly
function test_divisible_signed_pow2(mutable t: &testing::T) {
    let mutable i: int64 = 0
    let mutable pow2 = ([int64]) { 1, 1 << 1, 1 << 2, 1 << 3, 1 << 4, 1 << 5, 1 << 6, 1 << 7, 1 << 8, 1 << 9, 1 << 10, 1 << 11, 1 << 12, 1 << 13, 1 << 14 }
    {
        i = math::MIN_INT8
        while i <= math::MAX_INT8 {
            {
                let (mutable want, mutable got) = (((i as int8) % (pow2[1] as int8)) == 0, divisible_int8_2to1((i as int8)))
                if got != want {
                    t.errorf("divisible_int8_2to1(%d) = %v want %v", i, got, want)
                }
            }
            {
                let (mutable want_1, mutable got_1) = (((i as int8) % (pow2[2] as int8)) == 0, divisible_int8_2to2((i as int8)))
                if got_1 != want_1 {
                    t.errorf("divisible_int8_2to2(%d) = %v want %v", i, got_1, want_1)
                }
            }
            {
                let (mutable want_2, mutable got_2) = (((i as int8) % (pow2[3] as int8)) == 0, divisible_int8_2to3((i as int8)))
                if got_2 != want_2 {
                    t.errorf("divisible_int8_2to3(%d) = %v want %v", i, got_2, want_2)
                }
            }
            {
                let (mutable want_3, mutable got_3) = (((i as int8) % (pow2[4] as int8)) == 0, divisible_int8_2to4((i as int8)))
                if got_3 != want_3 {
                    t.errorf("divisible_int8_2to4(%d) = %v want %v", i, got_3, want_3)
                }
            }
            {
                let (mutable want_4, mutable got_4) = (((i as int8) % (pow2[5] as int8)) == 0, divisible_int8_2to5((i as int8)))
                if got_4 != want_4 {
                    t.errorf("divisible_int8_2to5(%d) = %v want %v", i, got_4, want_4)
                }
            }
            {
                let (mutable want_5, mutable got_5) = (((i as int8) % (pow2[6] as int8)) == 0, divisible_int8_2to6((i as int8)))
                if got_5 != want_5 {
                    t.errorf("divisible_int8_2to6(%d) = %v want %v", i, got_5, want_5)
                }
            }
            i += 1
        }
    }
    {
        i = math::MIN_INT16
        while i <= math::MAX_INT16 {
            {
                let (mutable want_6, mutable got_6) = (((i as int16) % (pow2[1] as int16)) == 0, divisible_int16_2to1((i as int16)))
                if got_6 != want_6 {
                    t.errorf("divisible_int16_2to1(%d) = %v want %v", i, got_6, want_6)
                }
            }
            {
                let (mutable want_7, mutable got_7) = (((i as int16) % (pow2[2] as int16)) == 0, divisible_int16_2to2((i as int16)))
                if got_7 != want_7 {
                    t.errorf("divisible_int16_2to2(%d) = %v want %v", i, got_7, want_7)
                }
            }
            {
                let (mutable want_8, mutable got_8) = (((i as int16) % (pow2[3] as int16)) == 0, divisible_int16_2to3((i as int16)))
                if got_8 != want_8 {
                    t.errorf("divisible_int16_2to3(%d) = %v want %v", i, got_8, want_8)
                }
            }
            {
                let (mutable want_9, mutable got_9) = (((i as int16) % (pow2[4] as int16)) == 0, divisible_int16_2to4((i as int16)))
                if got_9 != want_9 {
                    t.errorf("divisible_int16_2to4(%d) = %v want %v", i, got_9, want_9)
                }
            }
            {
                let (mutable want_10, mutable got_10) = (((i as int16) % (pow2[5] as int16)) == 0, divisible_int16_2to5((i as int16)))
                if got_10 != want_10 {
                    t.errorf("divisible_int16_2to5(%d) = %v want %v", i, got_10, want_10)
                }
            }
            {
                let (mutable want_11, mutable got_11) = (((i as int16) % (pow2[6] as int16)) == 0, divisible_int16_2to6((i as int16)))
                if got_11 != want_11 {
                    t.errorf("divisible_int16_2to6(%d) = %v want %v", i, got_11, want_11)
                }
            }
            {
                let (mutable want_12, mutable got_12) = (((i as int16) % (pow2[7] as int16)) == 0, divisible_int16_2to7((i as int16)))
                if got_12 != want_12 {
                    t.errorf("divisible_int16_2to7(%d) = %v want %v", i, got_12, want_12)
                }
            }
            {
                let (mutable want_13, mutable got_13) = (((i as int16) % (pow2[8] as int16)) == 0, divisible_int16_2to8((i as int16)))
                if got_13 != want_13 {
                    t.errorf("divisible_int16_2to8(%d) = %v want %v", i, got_13, want_13)
                }
            }
            {
                let (mutable want_14, mutable got_14) = (((i as int16) % (pow2[9] as int16)) == 0, divisible_int16_2to9((i as int16)))
                if got_14 != want_14 {
                    t.errorf("divisible_int16_2to9(%d) = %v want %v", i, got_14, want_14)
                }
            }
            {
                let (mutable want_15, mutable got_15) = (((i as int16) % (pow2[10] as int16)) == 0, divisible_int16_2to10((i as int16)))
                if got_15 != want_15 {
                    t.errorf("divisible_int16_2to10(%d) = %v want %v", i, got_15, want_15)
                }
            }
            {
                let (mutable want_16, mutable got_16) = (((i as int16) % (pow2[11] as int16)) == 0, divisible_int16_2to11((i as int16)))
                if got_16 != want_16 {
                    t.errorf("divisible_int16_2to11(%d) = %v want %v", i, got_16, want_16)
                }
            }
            {
                let (mutable want_17, mutable got_17) = (((i as int16) % (pow2[12] as int16)) == 0, divisible_int16_2to12((i as int16)))
                if got_17 != want_17 {
                    t.errorf("divisible_int16_2to12(%d) = %v want %v", i, got_17, want_17)
                }
            }
            {
                let (mutable want_18, mutable got_18) = (((i as int16) % (pow2[13] as int16)) == 0, divisible_int16_2to13((i as int16)))
                if got_18 != want_18 {
                    t.errorf("divisible_int16_2to13(%d) = %v want %v", i, got_18, want_18)
                }
            }
            {
                let (mutable want_19, mutable got_19) = (((i as int16) % (pow2[14] as int16)) == 0, divisible_int16_2to14((i as int16)))
                if got_19 != want_19 {
                    t.errorf("divisible_int16_2to14(%d) = %v want %v", i, got_19, want_19)
                }
            }
            i += 1
        }
    }
    let mutable two4: int64 = 1 << 4
    let mutable two15: int64 = 1 << 15
    let mutable two26: int64 = 1 << 26
    let mutable two34: int64 = 1 << 34
    let mutable two48: int64 = 1 << 48
    let mutable two57: int64 = 1 << 57
    let mutable xs = ([int64]) { two4, two4 + 3, -3 * two4, (-3 * two4) + 1, two15, two15 + 3, -3 * two15, (-3 * two15) + 1, two26, two26 + 37, -5 * two26, (-5 * two26) + 2, two34, two34 + 356, -7 * two34, (-7 * two34) + 13, two48, two48 + 3000, -12 * two48, (-12 * two48) + 1111, two57, two57 + 397654, -15 * two57, (-15 * two57) + 11234 }
    for x in xs {
        if ((x as int32) as int64) == x {
            {
                let (mutable want_20, mutable got_20) = (((x as int32) % (two4 as int32)) == 0, divisible_int32_2to4((x as int32)))
                if got_20 != want_20 {
                    t.errorf("divisible_int32_2to4(%d) = %v want %v", x, got_20, want_20)
                }
            }
            {
                let (mutable want_21, mutable got_21) = (((x as int32) % (two15 as int32)) == 0, divisible_int32_2to15((x as int32)))
                if got_21 != want_21 {
                    t.errorf("divisible_int32_2to15(%d) = %v want %v", x, got_21, want_21)
                }
            }
            {
                let (mutable want_22, mutable got_22) = (((x as int32) % (two26 as int32)) == 0, divisible_int32_2to26((x as int32)))
                if got_22 != want_22 {
                    t.errorf("divisible_int32_2to26(%d) = %v want %v", x, got_22, want_22)
                }
            }
        }
        {
            let (mutable want_23, mutable got_23) = ((x % two4) == 0, divisible_int64_2to4(x))
            if got_23 != want_23 {
                t.errorf("divisible_int64_2to4(%d) = %v want %v", x, got_23, want_23)
            }
        }
        {
            let (mutable want_24, mutable got_24) = ((x % two15) == 0, divisible_int64_2to15(x))
            if got_24 != want_24 {
                t.errorf("divisible_int64_2to15(%d) = %v want %v", x, got_24, want_24)
            }
        }
        {
            let (mutable want_25, mutable got_25) = ((x % two26) == 0, divisible_int64_2to26(x))
            if got_25 != want_25 {
                t.errorf("divisible_int64_2to26(%d) = %v want %v", x, got_25, want_25)
            }
        }
        {
            let (mutable want_26, mutable got_26) = ((x % two34) == 0, divisible_int64_2to34(x))
            if got_26 != want_26 {
                t.errorf("divisible_int64_2to34(%d) = %v want %v", x, got_26, want_26)
            }
        }
        {
            let (mutable want_27, mutable got_27) = ((x % two48) == 0, divisible_int64_2to48(x))
            if got_27 != want_27 {
                t.errorf("divisible_int64_2to48(%d) = %v want %v", x, got_27, want_27)
            }
        }
        {
            let (mutable want_28, mutable got_28) = ((x % two57) == 0, divisible_int64_2to57(x))
            if got_28 != want_28 {
                t.errorf("divisible_int64_2to57(%d) = %v want %v", x, got_28, want_28)
            }
        }
    }
}

function div6_uint8(mutable n: uint8) -> boolean {
    return (n % 6) == 0
}

//x:noinline
function div6_uint16(mutable n: uint16) -> boolean {
    return (n % 6) == 0
}

//x:noinline
function div6_uint32(mutable n: uint32) -> boolean {
    return (n % 6) == 0
}

//x:noinline
function div6_uint64(mutable n: uint64) -> boolean {
    return (n % 6) == 0
}

//x:noinline
function div19_uint8(mutable n: uint8) -> boolean {
    return (n % 19) == 0
}

//x:noinline
function div19_uint16(mutable n: uint16) -> boolean {
    return (n % 19) == 0
}

//x:noinline
function div19_uint32(mutable n: uint32) -> boolean {
    return (n % 19) == 0
}

//x:noinline
function div19_uint64(mutable n: uint64) -> boolean {
    return (n % 19) == 0
}

//x:noinline
function div6_int8(mutable n: int8) -> boolean {
    return (n % 6) == 0
}

//x:noinline
function div6_int16(mutable n: int16) -> boolean {
    return (n % 6) == 0
}

//x:noinline
function div6_int32(mutable n: int32) -> boolean {
    return (n % 6) == 0
}

//x:noinline
function div6_int64(mutable n: int64) -> boolean {
    return (n % 6) == 0
}

//x:noinline
function div19_int8(mutable n: int8) -> boolean {
    return (n % 19) == 0
}

//x:noinline
function div19_int16(mutable n: int16) -> boolean {
    return (n % 19) == 0
}

//x:noinline
function div19_int32(mutable n: int32) -> boolean {
    return (n % 19) == 0
}

//x:noinline
function div19_int64(mutable n: int64) -> boolean {
    return (n % 19) == 0
}

// These have to be global to avoid getting constant-folded in the function body:
// as locals, prove can see that they are actually constants.
let sixu: uint64 = 6
let nineteenu: uint64 = 19
let sixs: int64 = 6
let nineteens: int64 = 19

// testDivisibility confirms that rewrite rules x%c ==0 for c constant are correct.
function test_divisibility(mutable t: &testing::T) {
    {
        let mutable i = (0 as uint64)
        while i <= math::MAX_UINT16 {
            if i <= math::MAX_UINT8 {
                {
                    let (mutable want, mutable got) = (((i as uint8) % (sixu as uint8)) == 0, div6_uint8((i as uint8)))
                    if got != want {
                        t.errorf("div6_uint8(%d) = %v want %v", i, got, want)
                    }
                }
                {
                    let (mutable want_1, mutable got_1) = (((i as uint8) % (nineteenu as uint8)) == 0, div19_uint8((i as uint8)))
                    if got_1 != want_1 {
                        t.errorf("div19_uint8(%d) = %v want %v", i, got_1, want_1)
                    }
                }
            }
            {
                let (mutable want_2, mutable got_2) = (((i as uint16) % (sixu as uint16)) == 0, div6_uint16((i as uint16)))
                if got_2 != want_2 {
                    t.errorf("div6_uint16(%d) = %v want %v", i, got_2, want_2)
                }
            }
            {
                let (mutable want_3, mutable got_3) = (((i as uint16) % (nineteenu as uint16)) == 0, div19_uint16((i as uint16)))
                if got_3 != want_3 {
                    t.errorf("div19_uint16(%d) = %v want %v", i, got_3, want_3)
                }
            }
            i += 1
        }
    }
    let (mutable maxu32, mutable maxu64) = (math::MAX_UINT32, math::MAX_UINT64)
    let mutable xu = ([uint64]) { 0, 1, 2, 3, 4, 5, sixu, 2 * sixu, 3 * sixu, 5 * sixu, 12345 * sixu, sixu + 1, (2 * sixu) - 5, (3 * sixu) + 3, (5 * sixu) + 4, (12345 * sixu) - 2, nineteenu, 2 * nineteenu, 3 * nineteenu, 5 * nineteenu, 12345 * nineteenu, nineteenu + 1, (2 * nineteenu) - 5, (3 * nineteenu) + 3, (5 * nineteenu) + 4, (12345 * nineteenu) - 2, maxu32, maxu32 - 1, maxu32 - 2, maxu32 - 3, maxu32 - 4, maxu32 - 5, maxu32 - 6, maxu32 - 7, maxu32 - 8, maxu32 - 9, maxu32 - 10, maxu32 - 11, maxu32 - 12, maxu32 - 13, maxu32 - 14, maxu32 - 15, maxu32 - 16, maxu32 - 17, maxu32 - 18, maxu32 - 19, maxu32 - 20, maxu64, maxu64 - 1, maxu64 - 2, maxu64 - 3, maxu64 - 4, maxu64 - 5, maxu64 - 6, maxu64 - 7, maxu64 - 8, maxu64 - 9, maxu64 - 10, maxu64 - 11, maxu64 - 12, maxu64 - 13, maxu64 - 14, maxu64 - 15, maxu64 - 16, maxu64 - 17, maxu64 - 18, maxu64 - 19, maxu64 - 20 }
    for x in xu {
        if x <= maxu32 {
            {
                let (mutable want_4, mutable got_4) = (((x as uint32) % (sixu as uint32)) == 0, div6_uint32((x as uint32)))
                if got_4 != want_4 {
                    t.errorf("div6_uint32(%d) = %v want %v", x, got_4, want_4)
                }
            }
            {
                let (mutable want_5, mutable got_5) = (((x as uint32) % (nineteenu as uint32)) == 0, div19_uint32((x as uint32)))
                if got_5 != want_5 {
                    t.errorf("div19_uint32(%d) = %v want %v", x, got_5, want_5)
                }
            }
        }
        {
            let (mutable want_6, mutable got_6) = ((x % sixu) == 0, div6_uint64(x))
            if got_6 != want_6 {
                t.errorf("div6_uint64(%d) = %v want %v", x, got_6, want_6)
            }
        }
        {
            let (mutable want_7, mutable got_7) = ((x % nineteenu) == 0, div19_uint64(x))
            if got_7 != want_7 {
                t.errorf("div19_uint64(%d) = %v want %v", x, got_7, want_7)
            }
        }
    }
    {
        let mutable i_1 = (math::MIN_INT16 as int64)
        while i_1 <= math::MAX_INT16 {
            if (math::MIN_INT8 <= i_1) and (i_1 <= math::MAX_INT8) {
                {
                    let (mutable want_8, mutable got_8) = (((i_1 as int8) % (sixs as int8)) == 0, div6_int8((i_1 as int8)))
                    if got_8 != want_8 {
                        t.errorf("div6_int8(%d) = %v want %v", i_1, got_8, want_8)
                    }
                }
                {
                    let (mutable want_9, mutable got_9) = (((i_1 as int8) % (nineteens as int8)) == 0, div19_int8((i_1 as int8)))
                    if got_9 != want_9 {
                        t.errorf("div19_int8(%d) = %v want %v", i_1, got_9, want_9)
                    }
                }
            }
            {
                let (mutable want_10, mutable got_10) = (((i_1 as int16) % (sixs as int16)) == 0, div6_int16((i_1 as int16)))
                if got_10 != want_10 {
                    t.errorf("div6_int16(%d) = %v want %v", i_1, got_10, want_10)
                }
            }
            {
                let (mutable want_11, mutable got_11) = (((i_1 as int16) % (nineteens as int16)) == 0, div19_int16((i_1 as int16)))
                if got_11 != want_11 {
                    t.errorf("div19_int16(%d) = %v want %v", i_1, got_11, want_11)
                }
            }
            i_1 += 1
        }
    }
    let (mutable mini32, mutable maxi32, mutable mini64, mutable maxi64) = (math::MIN_INT32, math::MAX_INT32, math::MIN_INT64, math::MAX_INT64)
    let mutable xs = ([int64]) { 0, 1, 2, 3, 4, 5, -1, -2, -3, -4, -5, sixs, 2 * sixs, 3 * sixs, 5 * sixs, 12345 * sixs, sixs + 1, (2 * sixs) - 5, (3 * sixs) + 3, (5 * sixs) + 4, (12345 * sixs) - 2, -sixs, -2 * sixs, -3 * sixs, -5 * sixs, -12345 * sixs, -sixs + 1, (-2 * sixs) - 5, (-3 * sixs) + 3, (-5 * sixs) + 4, (-12345 * sixs) - 2, nineteens, 2 * nineteens, 3 * nineteens, 5 * nineteens, 12345 * nineteens, nineteens + 1, (2 * nineteens) - 5, (3 * nineteens) + 3, (5 * nineteens) + 4, (12345 * nineteens) - 2, -nineteens, -2 * nineteens, -3 * nineteens, -5 * nineteens, -12345 * nineteens, -nineteens + 1, (-2 * nineteens) - 5, (-3 * nineteens) + 3, (-5 * nineteens) + 4, (-12345 * nineteens) - 2, mini32, mini32 + 1, mini32 + 2, mini32 + 3, mini32 + 4, mini32 + 5, mini32 + 6, mini32 + 7, mini32 + 8, mini32 + 9, mini32 + 10, mini32 + 11, mini32 + 12, mini32 + 13, mini32 + 14, mini32 + 15, mini32 + 16, mini32 + 17, mini32 + 18, mini32 + 19, mini32 + 20, maxi32, maxi32 - 1, maxi32 - 2, maxi32 - 3, maxi32 - 4, maxi32 - 5, maxi32 - 6, maxi32 - 7, maxi32 - 8, maxi32 - 9, maxi32 - 10, maxi32 - 11, maxi32 - 12, maxi32 - 13, maxi32 - 14, maxi32 - 15, maxi32 - 16, maxi32 - 17, maxi32 - 18, maxi32 - 19, maxi32 - 20, mini64, mini64 + 1, mini64 + 2, mini64 + 3, mini64 + 4, mini64 + 5, mini64 + 6, mini64 + 7, mini64 + 8, mini64 + 9, mini64 + 10, mini64 + 11, mini64 + 12, mini64 + 13, mini64 + 14, mini64 + 15, mini64 + 16, mini64 + 17, mini64 + 18, mini64 + 19, mini64 + 20, maxi64, maxi64 - 1, maxi64 - 2, maxi64 - 3, maxi64 - 4, maxi64 - 5, maxi64 - 6, maxi64 - 7, maxi64 - 8, maxi64 - 9, maxi64 - 10, maxi64 - 11, maxi64 - 12, maxi64 - 13, maxi64 - 14, maxi64 - 15, maxi64 - 16, maxi64 - 17, maxi64 - 18, maxi64 - 19, maxi64 - 20 }
    for x_1 in xs {
        if (mini32 <= x_1) and (x_1 <= maxi32) {
            {
                let (mutable want_12, mutable got_12) = (((x_1 as int32) % (sixs as int32)) == 0, div6_int32((x_1 as int32)))
                if got_12 != want_12 {
                    t.errorf("div6_int32(%d) = %v want %v", x_1, got_12, want_12)
                }
            }
            {
                let (mutable want_13, mutable got_13) = (((x_1 as int32) % (nineteens as int32)) == 0, div19_int32((x_1 as int32)))
                if got_13 != want_13 {
                    t.errorf("div19_int32(%d) = %v want %v", x_1, got_13, want_13)
                }
            }
        }
        {
            let (mutable want_14, mutable got_14) = ((x_1 % sixs) == 0, div6_int64(x_1))
            if got_14 != want_14 {
                t.errorf("div6_int64(%d) = %v want %v", x_1, got_14, want_14)
            }
        }
        {
            let (mutable want_15, mutable got_15) = ((x_1 % nineteens) == 0, div19_int64(x_1))
            if got_15 != want_15 {
                t.errorf("div19_int64(%d) = %v want %v", x_1, got_15, want_15)
            }
        }
    }
}

//x:noinline
function gen_rev16_1(mutable c: uint64) -> uint64 {
    let mutable b_1 = ((c & 0xff00ff00ff00ff00) >> 8) | ((c & 0x00ff00ff00ff00ff) << 8)
    return b_1
}

//x:noinline
function gen_rev16_2(mutable c: uint64) -> uint64 {
    let mutable b_1 = ((c & 0xff00ff00) >> 8) | ((c & 0x00ff00ff) << 8)
    return b_1
}

//x:noinline
function gen_rev16_w(mutable c: uint32) -> uint32 {
    let mutable b_1 = ((c & 0xff00ff00) >> 8) | ((c & 0x00ff00ff) << 8)
    return b_1
}

export function test_rev16(mutable t: &testing::T) {
    let mutable x = (0x8f7f6f5f4f3f2f1f as uint64)
    let mutable want1 = (0x7f8f5f6f3f4f1f2f as uint64)
    let mutable want2 = (0x3f4f1f2f as uint64)
    let mutable got1 = gen_rev16_1(x)
    if got1 != want1 {
        t.errorf("genREV16_1(%#x) = %#x want %#x", x, got1, want1)
    }
    let mutable got2 = gen_rev16_2(x)
    if got2 != want2 {
        t.errorf("genREV16_2(%#x) = %#x want %#x", x, got2, want2)
    }
}

export function test_rev16_w(mutable t: &testing::T) {
    let mutable x = (0x4f3f2f1f as uint32)
    let mutable want = (0x3f4f1f2f as uint32)
    let mutable got = gen_rev16_w(x)
    if got != want {
        t.errorf("genREV16W(%#x) = %#x want %#x", x, got, want)
    }
}
