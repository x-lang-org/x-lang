// Copyright 2016 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/cmd/compile/internal/test/float_test.go
module test

import math
import testing

//go:noinline
function compare1(a: float, b: float) -> boolean {
    return a < b
}

//go:noinline
function compare2(a: float32, b: float32) -> boolean {
    return a < b
}

export function test_float_compare(mutable t: &testing::T) {
    if not compare1(3, 5) {
        t.common.errorf("compare1 returned false")
    }
    if not compare2(3, 5) {
        t.common.errorf("compare2 returned false")
    }
}

export function test_float_compare_folded(mutable t: &testing::T) {
    let d1 = 1 as float
    let d3 = 3 as float
    let d5 = 5 as float
    let d9 = 9 as float
    if d3 == d5 {
        t.common.errorf("d3 == d5 returned true")
    }
    if d3 != d3 {
        t.common.errorf("d3 != d3 returned true")
    }
    if d3 > d5 {
        t.common.errorf("d3 > d5 returned true")
    }
    if d3 >= d9 {
        t.common.errorf("d3 >= d9 returned true")
    }
    if d5 < d1 {
        t.common.errorf("d5 < d1 returned true")
    }
    if d9 <= d1 {
        t.common.errorf("d9 <= d1 returned true")
    }
    if math::nan() == math::nan() {
        t.common.errorf("math.NaN() == math.NaN() returned true")
    }
    if math::nan() >= math::nan() {
        t.common.errorf("math.NaN() >= math.NaN() returned true")
    }
    if math::nan() <= math::nan() {
        t.common.errorf("math.NaN() <= math.NaN() returned true")
    }
    if math::copysign(math::nan(), -1) < math::nan() {
        t.common.errorf("math.Copysign(math.NaN(), -1) < math.NaN() returned true")
    }
    if math::inf(1) != math::inf(1) {
        t.common.errorf("math.Inf(1) != math.Inf(1) returned true")
    }
    if math::inf(-1) != math::inf(-1) {
        t.common.errorf("math.Inf(-1) != math.Inf(-1) returned true")
    }
    if math::copysign(0, -1) != 0 {
        t.common.errorf("math.Copysign(0, -1) != 0 returned true")
    }
    if math::copysign(0, -1) < 0 {
        t.common.errorf("math.Copysign(0, -1) < 0 returned true")
    }
    if 0 > math::copysign(0, -1) {
        t.common.errorf("0 > math.Copysign(0, -1) returned true")
    }
    let s1 = 1 as float32
    let s3 = 3 as float32
    let s5 = 5 as float32
    let s9 = 9 as float32
    if s3 == s5 {
        t.common.errorf("s3 == s5 returned true")
    }
    if s3 != s3 {
        t.common.errorf("s3 != s3 returned true")
    }
    if s3 > s5 {
        t.common.errorf("s3 > s5 returned true")
    }
    if s3 >= s9 {
        t.common.errorf("s3 >= s9 returned true")
    }
    if s5 < s1 {
        t.common.errorf("s5 < s1 returned true")
    }
    if s9 <= s1 {
        t.common.errorf("s9 <= s1 returned true")
    }
    let s_pos_nan = math::nan() as float32
    let s_neg_nan = math::copysign(math::nan(), -1) as float32
    if s_pos_nan == s_pos_nan {
        t.common.errorf("sPosNaN == sPosNaN returned true")
    }
    if s_pos_nan >= s_pos_nan {
        t.common.errorf("sPosNaN >= sPosNaN returned true")
    }
    if s_pos_nan <= s_pos_nan {
        t.common.errorf("sPosNaN <= sPosNaN returned true")
    }
    if s_neg_nan < s_pos_nan {
        t.common.errorf("sNegNaN < sPosNaN returned true")
    }
    let s_pos_inf = math::inf(1) as float32
    let s_neg_inf = math::inf(-1) as float32
    if s_pos_inf != s_pos_inf {
        t.common.errorf("sPosInf != sPosInf returned true")
    }
    if s_neg_inf != s_neg_inf {
        t.common.errorf("sNegInf != sNegInf returned true")
    }
    let s_neg_zero = math::copysign(0, -1) as float32
    if s_neg_zero != 0 {
        t.common.errorf("sNegZero != 0 returned true")
    }
    if s_neg_zero < 0 {
        t.common.errorf("sNegZero < 0 returned true")
    }
    if 0 > s_neg_zero {
        t.common.errorf("0 > sNegZero returned true")
    }
}

//go:noinline
function cvt1(a: float) -> uint64 {
    return a as uint64
}

//go:noinline
function cvt2(a: float) -> uint32 {
    return a as uint32
}

//go:noinline
function cvt3(a: float32) -> uint64 {
    return a as uint64
}

//go:noinline
function cvt4(a: float32) -> uint32 {
    return a as uint32
}

//go:noinline
function cvt5(a: float) -> int64 {
    return a as int64
}

//go:noinline
function cvt6(a: float) -> int32 {
    return a as int32
}

//go:noinline
function cvt7(a: float32) -> int64 {
    return a as int64
}

//go:noinline
function cvt8(a: float32) -> int32 {
    return a as int32
}

// make sure to cover int, uint cases (issue #16738)
//go:noinline
function cvt9(a: float) -> integer {
    return a as integer
}

//go:noinline
function cvt10(a: float) -> uint {
    return a as uint
}

//go:noinline
function cvt11(a: float32) -> integer {
    return a as integer
}

//go:noinline
function cvt12(a: float32) -> uint {
    return a as uint
}

//go:noinline
function f2i64p(v: float) -> &int64 {
    return ip64((v / 0.1) as int64)
}

//go:noinline
function ip64(mutable v: int64) -> &int64 {
    return &v
}

export function test_float_convert(mutable t: &testing::T) {
    {
        let got = cvt1(3.5)
        if got != 3 {
            t.common.errorf("cvt1 got %d, wanted 3", got)
        }
    }
    {
        let got = cvt2(3.5)
        if got != 3 {
            t.common.errorf("cvt2 got %d, wanted 3", got)
        }
    }
    {
        let got = cvt3(3.5)
        if got != 3 {
            t.common.errorf("cvt3 got %d, wanted 3", got)
        }
    }
    {
        let got = cvt4(3.5)
        if got != 3 {
            t.common.errorf("cvt4 got %d, wanted 3", got)
        }
    }
    {
        let got = cvt5(3.5)
        if got != 3 {
            t.common.errorf("cvt5 got %d, wanted 3", got)
        }
    }
    {
        let got = cvt6(3.5)
        if got != 3 {
            t.common.errorf("cvt6 got %d, wanted 3", got)
        }
    }
    {
        let got = cvt7(3.5)
        if got != 3 {
            t.common.errorf("cvt7 got %d, wanted 3", got)
        }
    }
    {
        let got = cvt8(3.5)
        if got != 3 {
            t.common.errorf("cvt8 got %d, wanted 3", got)
        }
    }
    {
        let got = cvt9(3.5)
        if got != 3 {
            t.common.errorf("cvt9 got %d, wanted 3", got)
        }
    }
    {
        let got = cvt10(3.5)
        if got != 3 {
            t.common.errorf("cvt10 got %d, wanted 3", got)
        }
    }
    {
        let got = cvt11(3.5)
        if got != 3 {
            t.common.errorf("cvt11 got %d, wanted 3", got)
        }
    }
    {
        let got = cvt12(3.5)
        if got != 3 {
            t.common.errorf("cvt12 got %d, wanted 3", got)
        }
    }
    {
        let got = *f2i64p(10)
        if got != 100 {
            t.common.errorf("f2i64p got %d, wanted 100", got)
        }
    }
}

export function test_float_convert_folded(mutable t: &testing::T) {
    let u64 = (1 << 63) as uint64
    let u32 = (1 << 31) as uint32
    let u16 = (1 << 15) as uint16
    let u8 = (1 << 7) as uint8
    let i64 = (-1 << 63) as int64
    let i32 = (-1 << 31) as int32
    let i16 = (-1 << 15) as int16
    let i8 = (-1 << 7) as int8
    let du64 = (1 << 63) as float
    let du32 = (1 << 31) as float
    let du16 = (1 << 15) as float
    let du8 = (1 << 7) as float
    let di64 = (-1 << 63) as float
    let di32 = (-1 << 31) as float
    let di16 = (-1 << 15) as float
    let di8 = (-1 << 7) as float
    let su64 = (1 << 63) as float32
    let su32 = (1 << 31) as float32
    let su16 = (1 << 15) as float32
    let su8 = (1 << 7) as float32
    let si64 = (-1 << 63) as float32
    let si32 = (-1 << 31) as float32
    let si16 = (-1 << 15) as float32
    let si8 = (-1 << 7) as float32
    if u64 as float != du64 {
        t.common.errorf("float64(u64) != du64")
    }
    if u32 as float != du32 {
        t.common.errorf("float64(u32) != du32")
    }
    if u16 as float != du16 {
        t.common.errorf("float64(u16) != du16")
    }
    if u8 as float != du8 {
        t.common.errorf("float64(u8) != du8")
    }
    if i64 as float != di64 {
        t.common.errorf("float64(i64) != di64")
    }
    if i32 as float != di32 {
        t.common.errorf("float64(i32) != di32")
    }
    if i16 as float != di16 {
        t.common.errorf("float64(i16) != di16")
    }
    if i8 as float != di8 {
        t.common.errorf("float64(i8) != di8")
    }
    if u64 as float32 != su64 {
        t.common.errorf("float32(u64) != su64")
    }
    if u32 as float32 != su32 {
        t.common.errorf("float32(u32) != su32")
    }
    if u16 as float32 != su16 {
        t.common.errorf("float32(u16) != su16")
    }
    if u8 as float32 != su8 {
        t.common.errorf("float32(u8) != su8")
    }
    if i64 as float32 != si64 {
        t.common.errorf("float32(i64) != si64")
    }
    if i32 as float32 != si32 {
        t.common.errorf("float32(i32) != si32")
    }
    if i16 as float32 != si16 {
        t.common.errorf("float32(i16) != si16")
    }
    if i8 as float32 != si8 {
        t.common.errorf("float32(i8) != si8")
    }
    if du64 as uint64 != u64 {
        t.common.errorf("uint64(du64) != u64")
    }
    if du32 as uint32 != u32 {
        t.common.errorf("uint32(du32) != u32")
    }
    if du16 as uint16 != u16 {
        t.common.errorf("uint16(du16) != u16")
    }
    if du8 as uint8 != u8 {
        t.common.errorf("uint8(du8) != u8")
    }
    if di64 as int64 != i64 {
        t.common.errorf("int64(di64) != i64")
    }
    if di32 as int32 != i32 {
        t.common.errorf("int32(di32) != i32")
    }
    if di16 as int16 != i16 {
        t.common.errorf("int16(di16) != i16")
    }
    if di8 as int8 != i8 {
        t.common.errorf("int8(di8) != i8")
    }
    if su64 as uint64 != u64 {
        t.common.errorf("uint64(su64) != u64")
    }
    if su32 as uint32 != u32 {
        t.common.errorf("uint32(su32) != u32")
    }
    if su16 as uint16 != u16 {
        t.common.errorf("uint16(su16) != u16")
    }
    if su8 as uint8 != u8 {
        t.common.errorf("uint8(su8) != u8")
    }
    if si64 as int64 != i64 {
        t.common.errorf("int64(si64) != i64")
    }
    if si32 as int32 != i32 {
        t.common.errorf("int32(si32) != i32")
    }
    if si16 as int16 != i16 {
        t.common.errorf("int16(si16) != i16")
    }
    if si8 as int8 != i8 {
        t.common.errorf("int8(si8) != i8")
    }
}

export function test_float32_store_to_load_constant_fold(mutable t: &testing::T) {
    {
        const NAN = 0x7f800001 as uint32
        {
            let x = math::float32bits(math::float32frombits(NAN))
            if x != NAN {
                t.common.errorf("got %#x, want %#x", x, NAN)
            }
        }
    }
    {
        const NAN = 0x7fbfffff as uint32
        {
            let x = math::float32bits(math::float32frombits(NAN))
            if x != NAN {
                t.common.errorf("got %#x, want %#x", x, NAN)
            }
        }
    }
    {
        const NAN = 0xff800001 as uint32
        {
            let x = math::float32bits(math::float32frombits(NAN))
            if x != NAN {
                t.common.errorf("got %#x, want %#x", x, NAN)
            }
        }
    }
    {
        const NAN = 0xffbfffff as uint32
        {
            let x = math::float32bits(math::float32frombits(NAN))
            if x != NAN {
                t.common.errorf("got %#x, want %#x", x, NAN)
            }
        }
    }
    {
        const NAN = 0x7fc00000 as uint32
        {
            let x = math::float32bits(math::float32frombits(NAN))
            if x != NAN {
                t.common.errorf("got %#x, want %#x", x, NAN)
            }
        }
    }
    {
        const NAN = 0x7fffffff as uint32
        {
            let x = math::float32bits(math::float32frombits(NAN))
            if x != NAN {
                t.common.errorf("got %#x, want %#x", x, NAN)
            }
        }
    }
    {
        const NAN = 0x8fc00000 as uint32
        {
            let x = math::float32bits(math::float32frombits(NAN))
            if x != NAN {
                t.common.errorf("got %#x, want %#x", x, NAN)
            }
        }
    }
    {
        const NAN = 0x8fffffff as uint32
        {
            let x = math::float32bits(math::float32frombits(NAN))
            if x != NAN {
                t.common.errorf("got %#x, want %#x", x, NAN)
            }
        }
    }
    {
        const INF = 0x7f800000 as uint32
        {
            let x = math::float32bits(math::float32frombits(INF))
            if x != INF {
                t.common.errorf("got %#x, want %#x", x, INF)
            }
        }
    }
    {
        const NEG_INF = 0xff800000 as uint32
        {
            let x = math::float32bits(math::float32frombits(NEG_INF))
            if x != NEG_INF {
                t.common.errorf("got %#x, want %#x", x, NEG_INF)
            }
        }
    }
    {
        const ZERO = 0 as uint32
        {
            let x = math::float32bits(math::float32frombits(ZERO))
            if x != ZERO {
                t.common.errorf("got %#x, want %#x", x, ZERO)
            }
        }
    }
    {
        const NEG_ZERO = (1 << 31) as uint32
        {
            let x = math::float32bits(math::float32frombits(NEG_ZERO))
            if x != NEG_ZERO {
                t.common.errorf("got %#x, want %#x", x, NEG_ZERO)
            }
        }
    }
    {
        const ONE = 0x3f800000 as uint32
        {
            let x = math::float32bits(math::float32frombits(ONE))
            if x != ONE {
                t.common.errorf("got %#x, want %#x", x, ONE)
            }
        }
    }
    {
        const NEG_ONE = 0xbf800000 as uint32
        {
            let x = math::float32bits(math::float32frombits(NEG_ONE))
            if x != NEG_ONE {
                t.common.errorf("got %#x, want %#x", x, NEG_ONE)
            }
        }
    }
    {
        const FRAC = 0x3fc00000 as uint32
        {
            let x = math::float32bits(math::float32frombits(FRAC))
            if x != FRAC {
                t.common.errorf("got %#x, want %#x", x, FRAC)
            }
        }
    }
    {
        const NEG_FRAC = 0xbfc00000 as uint32
        {
            let x = math::float32bits(math::float32frombits(NEG_FRAC))
            if x != NEG_FRAC {
                t.common.errorf("got %#x, want %#x", x, NEG_FRAC)
            }
        }
    }
}

const SNAN32BITS: uint32 = 0x7f800001

const SNAN64BITS: uint64 = 0x7ff0000000000001

// Signaling NaNs as variables.
let snan32bits_var: uint32 = SNAN32BITS

let snan64bits_var: uint64 = SNAN64BITS

export function test_float_signaling_nan(mutable t: &testing::T) {
    let f32 = math::float32frombits(SNAN32BITS)
    let g32 = math::float32frombits(snan32bits_var)
    let x32 = math::float32bits(f32)
    let y32 = math::float32bits(g32)
    if x32 != y32 {
        t.common.errorf("got %x, want %x (diff=%x)", x32, y32, x32 ^ y32)
    }
    let f64 = math::float64frombits(SNAN64BITS)
    let g64 = math::float64frombits(snan64bits_var)
    let x64 = math::float64bits(f64)
    let y64 = math::float64bits(g64)
    if x64 != y64 {
        t.common.errorf("got %x, want %x (diff=%x)", x64, y64, x64 ^ y64)
    }
}

export function test_float_signaling_nan_conversion(mutable t: &testing::T) {
    let s32 = math::float32frombits(snan32bits_var)
    if s32 == s32 {
        t.common.errorf("converting a NaN did not result in a NaN")
    }
    let s64 = math::float64frombits(snan64bits_var)
    if s64 == s64 {
        t.common.errorf("converting a NaN did not result in a NaN")
    }
}

export function test_float_signaling_nan_conversion_const(mutable t: &testing::T) {
    let s32 = math::float32frombits(SNAN32BITS)
    if s32 == s32 {
        t.common.errorf("converting a NaN did not result in a NaN")
    }
    let s64 = math::float64frombits(SNAN64BITS)
    if s64 == s64 {
        t.common.errorf("converting a NaN did not result in a NaN")
    }
}

//go:noinline
function is_pos_inf(x: float) -> boolean {
    return math::is_inf(x, 1)
}

//go:noinline
function is_pos_inf_eq(x: float) -> boolean {
    return x == math::inf(1)
}

//go:noinline
function is_pos_inf_cmp(x: float) -> boolean {
    return x > math::MAX_FLOAT64
}

//go:noinline
function is_not_pos_inf(x: float) -> boolean {
    return not math::is_inf(x, 1)
}

//go:noinline
function is_not_pos_inf_eq(x: float) -> boolean {
    return x != math::inf(1)
}

//go:noinline
function is_not_pos_inf_cmp(x: float) -> boolean {
    return x <= math::MAX_FLOAT64
}

//go:noinline
function is_neg_inf(x: float) -> boolean {
    return math::is_inf(x, -1)
}

//go:noinline
function is_neg_inf_eq(x: float) -> boolean {
    return x == math::inf(-1)
}

//go:noinline
function is_neg_inf_cmp(x: float) -> boolean {
    return x < -math::MAX_FLOAT64
}

//go:noinline
function is_not_neg_inf(x: float) -> boolean {
    return not math::is_inf(x, -1)
}

//go:noinline
function is_not_neg_inf_eq(x: float) -> boolean {
    return x != math::inf(-1)
}

//go:noinline
function is_not_neg_inf_cmp(x: float) -> boolean {
    return x >= -math::MAX_FLOAT64
}

export function test_inf(mutable t: &testing::T) {
    let tests: [struct { value: float, is_pos_inf: boolean, is_neg_inf: boolean, is_nan: boolean }] = [
        struct { value: float, is_pos_inf: boolean, is_neg_inf: boolean, is_nan: boolean } { value: math::inf(1), is_pos_inf: true },
        struct { value: float, is_pos_inf: boolean, is_neg_inf: boolean, is_nan: boolean } { value: math::MAX_FLOAT64 },
        struct { value: float, is_pos_inf: boolean, is_neg_inf: boolean, is_nan: boolean } { value: math::inf(-1), is_neg_inf: true },
        struct { value: float, is_pos_inf: boolean, is_neg_inf: boolean, is_nan: boolean } { value: -math::MAX_FLOAT64 },
        struct { value: float, is_pos_inf: boolean, is_neg_inf: boolean, is_nan: boolean } { value: math::nan(), is_nan: true }
    ]
    let check = function(name: string, f: (float) -> boolean, value: float, want: boolean) {
        let got = f(value)
        if got != want {
            t.common.errorf("%v(%g): want %v, got %v", name, value, want, got)
        }
    }
    for test in tests {
        check("isPosInf", is_pos_inf, test.value, test.is_pos_inf)
        check("isPosInfEq", is_pos_inf_eq, test.value, test.is_pos_inf)
        check("isPosInfCmp", is_pos_inf_cmp, test.value, test.is_pos_inf)
        check("isNotPosInf", is_not_pos_inf, test.value, not test.is_pos_inf)
        check("isNotPosInfEq", is_not_pos_inf_eq, test.value, not test.is_pos_inf)
        check("isNotPosInfCmp", is_not_pos_inf_cmp, test.value, not test.is_pos_inf and not test.is_nan)
        check("isNegInf", is_neg_inf, test.value, test.is_neg_inf)
        check("isNegInfEq", is_neg_inf_eq, test.value, test.is_neg_inf)
        check("isNegInfCmp", is_neg_inf_cmp, test.value, test.is_neg_inf)
        check("isNotNegInf", is_not_neg_inf, test.value, not test.is_neg_inf)
        check("isNotNegInfEq", is_not_neg_inf_eq, test.value, not test.is_neg_inf)
        check("isNotNegInfCmp", is_not_neg_inf_cmp, test.value, not test.is_neg_inf and not test.is_nan)
    }
}

//go:noinline
function is_nan_or_gt_zero64(x: float) -> boolean {
    return math::is_nan(x) or x > 0
}

//go:noinline
function is_nan_or_gte_zero64(x: float) -> boolean {
    return x >= 0 or math::is_nan(x)
}

//go:noinline
function is_nan_or_lt_zero64(x: float) -> boolean {
    return x < 0 or math::is_nan(x)
}

//go:noinline
function is_nan_or_lte_zero64(x: float) -> boolean {
    return math::is_nan(x) or x <= 0
}

export function test_fused_nan_checks64(mutable t: &testing::T) {
    let tests: [struct { value: float, is_zero: boolean, is_greater_than_zero: boolean, is_less_than_zero: boolean, is_nan: boolean }] = [
        struct { value: float, is_zero: boolean, is_greater_than_zero: boolean, is_less_than_zero: boolean, is_nan: boolean } { value: 0.0, is_zero: true },
        struct { value: float, is_zero: boolean, is_greater_than_zero: boolean, is_less_than_zero: boolean, is_nan: boolean } { value: math::copysign(0, -1), is_zero: true },
        struct { value: float, is_zero: boolean, is_greater_than_zero: boolean, is_less_than_zero: boolean, is_nan: boolean } { value: 1.0, is_greater_than_zero: true },
        struct { value: float, is_zero: boolean, is_greater_than_zero: boolean, is_less_than_zero: boolean, is_nan: boolean } { value: -1.0, is_less_than_zero: true },
        struct { value: float, is_zero: boolean, is_greater_than_zero: boolean, is_less_than_zero: boolean, is_nan: boolean } { value: math::inf(1), is_greater_than_zero: true },
        struct { value: float, is_zero: boolean, is_greater_than_zero: boolean, is_less_than_zero: boolean, is_nan: boolean } { value: math::inf(-1), is_less_than_zero: true },
        struct { value: float, is_zero: boolean, is_greater_than_zero: boolean, is_less_than_zero: boolean, is_nan: boolean } { value: math::nan(), is_nan: true }
    ]
    let check = function(name: string, f: (float) -> boolean, value: float, want: boolean) {
        let got = f(value)
        if got != want {
            t.common.errorf("%v(%g): want %v, got %v", name, value, want, got)
        }
    }
    for test in tests {
        check("isNaNOrGtZero64", is_nan_or_gt_zero64, test.value, test.is_nan or test.is_greater_than_zero)
        check("isNaNOrGteZero64", is_nan_or_gte_zero64, test.value, test.is_nan or test.is_greater_than_zero or test.is_zero)
        check("isNaNOrLtZero64", is_nan_or_lt_zero64, test.value, test.is_nan or test.is_less_than_zero)
        check("isNaNOrLteZero64", is_nan_or_lte_zero64, test.value, test.is_nan or test.is_less_than_zero or test.is_zero)
    }
}

//go:noinline
function is_nan_or_gt_zero32(x: float32) -> boolean {
    return x > 0 or x != x
}

//go:noinline
function is_nan_or_gte_zero32(x: float32) -> boolean {
    return x != x or x >= 0
}

//go:noinline
function is_nan_or_lt_zero32(x: float32) -> boolean {
    return x != x or x < 0
}

//go:noinline
function is_nan_or_lte_zero32(x: float32) -> boolean {
    return x <= 0 or x != x
}

export function test_fused_nan_checks32(mutable t: &testing::T) {
    let tests: [struct { value: float32, is_zero: boolean, is_greater_than_zero: boolean, is_less_than_zero: boolean, is_nan: boolean }] = [
        struct { value: float32, is_zero: boolean, is_greater_than_zero: boolean, is_less_than_zero: boolean, is_nan: boolean } { value: 0.0, is_zero: true },
        struct { value: float32, is_zero: boolean, is_greater_than_zero: boolean, is_less_than_zero: boolean, is_nan: boolean } { value: math::copysign(0, -1) as float32, is_zero: true },
        struct { value: float32, is_zero: boolean, is_greater_than_zero: boolean, is_less_than_zero: boolean, is_nan: boolean } { value: 1.0, is_greater_than_zero: true },
        struct { value: float32, is_zero: boolean, is_greater_than_zero: boolean, is_less_than_zero: boolean, is_nan: boolean } { value: -1.0, is_less_than_zero: true },
        struct { value: float32, is_zero: boolean, is_greater_than_zero: boolean, is_less_than_zero: boolean, is_nan: boolean } { value: math::inf(1) as float32, is_greater_than_zero: true },
        struct { value: float32, is_zero: boolean, is_greater_than_zero: boolean, is_less_than_zero: boolean, is_nan: boolean } { value: math::inf(-1) as float32, is_less_than_zero: true },
        struct { value: float32, is_zero: boolean, is_greater_than_zero: boolean, is_less_than_zero: boolean, is_nan: boolean } { value: math::nan() as float32, is_nan: true }
    ]
    let check = function(name: string, f: (float32) -> boolean, value: float32, want: boolean) {
        let got = f(value)
        if got != want {
            t.common.errorf("%v(%g): want %v, got %v", name, value, want, got)
        }
    }
    for test in tests {
        check("isNaNOrGtZero32", is_nan_or_gt_zero32, test.value, test.is_nan or test.is_greater_than_zero)
        check("isNaNOrGteZero32", is_nan_or_gte_zero32, test.value, test.is_nan or test.is_greater_than_zero or test.is_zero)
        check("isNaNOrLtZero32", is_nan_or_lt_zero32, test.value, test.is_nan or test.is_less_than_zero)
        check("isNaNOrLteZero32", is_nan_or_lte_zero32, test.value, test.is_nan or test.is_less_than_zero or test.is_zero)
    }
}

// MIN_NORMAL64 is the smallest float64 value that is not subnormal.
const MIN_NORMAL64 = 2.2250738585072014e-308

//go:noinline
function is_abs_less_than_min_normal64(x: float) -> boolean {
    return math::abs(x) < MIN_NORMAL64
}

//go:noinline
function is_less_than_min_normal64(x: float) -> boolean {
    return x < MIN_NORMAL64
}

//go:noinline
function is_greater_than_neg_min_normal64(x: float) -> boolean {
    return x > -MIN_NORMAL64
}

//go:noinline
function is_greater_than_or_equal_to_min_normal64(x: float) -> boolean {
    return math::abs(x) >= MIN_NORMAL64
}

export function test_subnormal_comparisons(mutable t: &testing::T) {
    let tests: [struct { value: float, is_abs_less_than_min_normal: boolean, is_positive: boolean, is_negative: boolean, is_nan: boolean }] = [
        struct { value: float, is_abs_less_than_min_normal: boolean, is_positive: boolean, is_negative: boolean, is_nan: boolean } { value: math::inf(1), is_positive: true },
        struct { value: float, is_abs_less_than_min_normal: boolean, is_positive: boolean, is_negative: boolean, is_nan: boolean } { value: math::MAX_FLOAT64, is_positive: true },
        struct { value: float, is_abs_less_than_min_normal: boolean, is_positive: boolean, is_negative: boolean, is_nan: boolean } { value: math::inf(-1), is_negative: true },
        struct { value: float, is_abs_less_than_min_normal: boolean, is_positive: boolean, is_negative: boolean, is_nan: boolean } { value: -math::MAX_FLOAT64, is_negative: true },
        struct { value: float, is_abs_less_than_min_normal: boolean, is_positive: boolean, is_negative: boolean, is_nan: boolean } { value: math::nan(), is_nan: true },
        struct { value: float, is_abs_less_than_min_normal: boolean, is_positive: boolean, is_negative: boolean, is_nan: boolean } { value: MIN_NORMAL64, is_positive: true },
        struct { value: float, is_abs_less_than_min_normal: boolean, is_positive: boolean, is_negative: boolean, is_nan: boolean } { value: MIN_NORMAL64 / 2, is_abs_less_than_min_normal: true, is_positive: true },
        struct { value: float, is_abs_less_than_min_normal: boolean, is_positive: boolean, is_negative: boolean, is_nan: boolean } { value: -MIN_NORMAL64, is_negative: true },
        struct { value: float, is_abs_less_than_min_normal: boolean, is_positive: boolean, is_negative: boolean, is_nan: boolean } { value: -MIN_NORMAL64 / 2, is_abs_less_than_min_normal: true, is_negative: true },
        struct { value: float, is_abs_less_than_min_normal: boolean, is_positive: boolean, is_negative: boolean, is_nan: boolean } { value: 0, is_abs_less_than_min_normal: true, is_positive: true },
        struct { value: float, is_abs_less_than_min_normal: boolean, is_positive: boolean, is_negative: boolean, is_nan: boolean } { value: math::copysign(0, -1), is_abs_less_than_min_normal: true, is_negative: true }
    ]
    let check = function(name: string, f: (float) -> boolean, value: float, want: boolean) {
        let got = f(value)
        if got != want {
            t.common.errorf("%v(%g): want %v, got %v", name, value, want, got)
        }
    }
    for test in tests {
        check("isAbsLessThanMinNormal64", is_abs_less_than_min_normal64, test.value, test.is_abs_less_than_min_normal)
        check("isLessThanMinNormal64", is_less_than_min_normal64, test.value, test.is_abs_less_than_min_normal or test.is_negative)
        check("isGreaterThanNegMinNormal64", is_greater_than_neg_min_normal64, test.value, test.is_abs_less_than_min_normal or test.is_positive)
        check("isGreaterThanOrEqualToMinNormal64", is_greater_than_or_equal_to_min_normal64, test.value, not test.is_abs_less_than_min_normal and not test.is_nan)
    }
}

let mutable sink_float: float = 0.0

export function benchmark_mul2(b: &testing::B) {
    {
        let mutable i = 0
        while i < b.n {
            let mutable m: float = 1
            {
                let mutable j = 0
                while j < 500 {
                    m *= 2
                    j += 1
                }
            }
            sink_float = m
            i += 1
        }
    }
}

export function benchmark_mul_neg2(b: &testing::B) {
    {
        let mutable i = 0
        while i < b.n {
            let mutable m: float = 1
            {
                let mutable j = 0
                while j < 500 {
                    m *= -2
                    j += 1
                }
            }
            sink_float = m
            i += 1
        }
    }
}
