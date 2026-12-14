// Copyright 2025 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
//go:build goexperiment.simd

// Translated from go1.27.5 src/simd/archsimd/internal/simd_test/simulation_helpers_test.go
module simd_test

import math
import math.bits
import unsafe

function rotl<T: Unsigned>(x: T, mutable dist: uint64) -> T {
    let size = (unsafe::sizeof(x) as uint64) * 8
    dist = dist & (size - 1)
    if dist == 0 {
        return x
    }
    return (x << dist) | (x >> (size - dist))
}

function rotr<T: Unsigned>(x: T, mutable dist: uint64) -> T {
    let size = (unsafe::sizeof(x) as uint64) * 8
    dist = dist & (size - 1)
    if dist == 0 {
        return x
    }
    return (x >> dist) | (x << (size - dist))
}

// rotl_of_slice returns a slice simulation of a left rotate
// of a specified distance.
function rotl_of_slice<T: Unsigned>(dist: uint64) -> ([T]) -> [T] {
    return map1<T>(function(x: T) -> T {
        return rotl(x, dist)
    })
}

// rotr_of_slice returns a slice simulation of a right rotate
// of a specified distance.
function rotr_of_slice<T: Unsigned>(dist: uint64) -> ([T]) -> [T] {
    return map1<T>(function(x: T) -> T {
        return rotr(x, dist)
    })
}

function curry2<T, U, V>(f: (T, U) -> V, y: U) -> (T) -> V {
    return function(x: T) -> V {
        return f(x, y)
    }
}

function curry1<T, U, V>(f: (T, U) -> V, x: T) -> (U) -> V {
    return function(y: U) -> V {
        return f(x, y)
    }
}

function less<T: Number>(x: T, y: T) -> boolean {
    return x < y
}

function less_equal<T: Number>(x: T, y: T) -> boolean {
    return x <= y
}

function greater<T: Number>(x: T, y: T) -> boolean {
    return x > y
}

function greater_equal<T: Number>(x: T, y: T) -> boolean {
    return x >= y
}

function equal<T: Number>(x: T, y: T) -> boolean {
    return x == y
}

function not_equal<T: Number>(x: T, y: T) -> boolean {
    return x != y
}

function is_nan<T: FloatValue>(x: T) -> boolean {
    return x != x
}

function abs<T: Number>(x: T) -> T {
    if x == 0 {
        return 0
    }
    if x < 0 {
        return -x
    }
    return x
}

function neg<T: Number>(x: T) -> T {
    return -x
}

function ones_count<T: IntegerValue>(x: T) -> T {
    let size = (unsafe::sizeof(x) as uint64) * 8
    return bits::ones_count64((x as uint64) & ((1 << size) - 1)) as T
}

function ceil<T: FloatValue>(x: T) -> T {
    return math::ceil(x as float) as T
}

function floor<T: FloatValue>(x: T) -> T {
    return math::floor(x as float) as T
}

function negate<T: IntegerValue>(x: T) -> T {
    return ~x
}

function round<T: FloatValue>(x: T) -> T {
    return math::round_to_even(x as float) as T
}

function sqrt<T: FloatValue>(x: T) -> T {
    return math::sqrt(x as float) as T
}

function trunc<T: FloatValue>(x: T) -> T {
    return math::trunc(x as float) as T
}

function add<T: Number>(x: T, y: T) -> T {
    return x + y
}

function sub<T: Number>(x: T, y: T) -> T {
    return x - y
}

function max_<T: Number>(x: T, y: T) -> T {
    return max(x, y)
}

function min_<T: Number>(x: T, y: T) -> T {
    return min(x, y)
}

// Also mulLow for integers
function mul<T: Number>(x: T, y: T) -> T {
    return x * y
}

function div<T: Number>(x: T, y: T) -> T {
    return x / y
}

function and_also<T: IntegerValue>(x: T, y: T) -> T {
    return x & y
}

function and_not_i<T: IntegerValue>(x: T, y: T) -> T {
    return x & ~y
}

function or_i<T: IntegerValue>(x: T, y: T) -> T {
    return x | y
}

function or_not_i<T: IntegerValue>(x: T, y: T) -> T {
    return x | ~y
}

function xor_i<T: IntegerValue>(x: T, y: T) -> T {
    return x ^ y
}

function ima<T: IntegerValue>(x: T, y: T, z: T) -> T {
    return x * y + z
}

function fma<T: FloatValue>(x: T, y: T, z: T) -> T {
    return math::fma(x as float, y as float, z as float) as T
}

function to_uint8<T: Number>(x: T) -> uint8 {
    return x as uint8
}

function to_uint16<T: Number>(x: T) -> uint16 {
    return x as uint16
}

function to_uint64<T: Number>(x: T) -> uint64 {
    return x as uint64
}

function to_uint32<T: Number>(x: T) -> uint32 {
    return x as uint32
}

function to_int8<T: Number>(x: T) -> int8 {
    return x as int8
}

function to_int16<T: Number>(x: T) -> int16 {
    return x as int16
}

function to_int32<T: Number>(x: T) -> int32 {
    return x as int32
}

function to_int64<T: Number>(x: T) -> int64 {
    return x as int64
}

function to_float32<T: Number>(x: T) -> float32 {
    return x as float32
}

function to_float64<T: Number>(x: T) -> float {
    return x as float
}

// X86 specific behavior for conversion from float to int32.
// If the value cannot be represented as int32, it returns -0x80000000.
function float_to_int32_x86<T: FloatValue>(x: T) -> int32 {
    when x as any is {
        float32 as y => {
            if y != y or y < math::MIN_INT32 or y >= math::MAX_INT32 {
                return -0x80000000
            }
        }
        float as y => {
            if y != y or y < math::MIN_INT32 or y > math::MAX_INT32 {
                return -0x80000000
            }
        }
    }
    return x as int32
}

// X86 specific behavior for conversion from float to int64.
// If the value cannot be represented as int64, it returns -0x80000000_00000000.
function float_to_int64_x86<T: FloatValue>(x: T) -> int64 {
    when x as any is {
        float32 as y => {
            if y != y or y < math::MIN_INT64 or y >= math::MAX_INT64 {
                return -0x80000000_00000000
            }
        }
        float as y => {
            if y != y or y < math::MIN_INT64 or y >= math::MAX_INT64 {
                return -0x80000000_00000000
            }
        }
    }
    return x as int64
}

// X86 specific behavior for conversion from float to uint32.
// If the value cannot be represented as uint32, it returns 1<<32 - 1.
function float_to_uint32_x86<T: FloatValue>(x: T) -> uint32 {
    when x as any is {
        float32 as y => {
            if y < 0 or y > math::MAX_UINT32 or y != y {
                return (1 << 32) - 1
            }
        }
        float as y => {
            if y < 0 or y > math::MAX_UINT32 or y != y {
                return (1 << 32) - 1
            }
        }
    }
    return x as uint32
}

// X86 specific behavior for conversion from float to uint64.
// If the value cannot be represented as uint64, it returns 1<<64 - 1.
function float_to_uint64_x86<T: FloatValue>(x: T) -> uint64 {
    when x as any is {
        float32 as y => {
            if y < 0 or y > math::MAX_UINT64 or y != y {
                return (1 << 64) - 1
            }
        }
        float as y => {
            if y < 0 or y > math::MAX_UINT64 or y != y {
                return (1 << 64) - 1
            }
        }
    }
    return x as uint64
}

function ceil_residue_for_precision<T: FloatValue>(mutable i: integer) -> (T) -> T {
    let mutable f = 1.0
    while i > 0 {
        f *= 2
        i -= 1
    }
    return function(x: T) -> T {
        let y = x as float
        if math::is_inf((x * (f as T)) as float, 0) {
            return 0
        }
        return (y - math::ceil(y * f) / f) as T
    }
}

function add_slice<T: Number>(x: [T], y: [T]) -> [T] {
    return map2<T>(add)(x, y)
}

function sub_slice<T: Number>(x: [T], y: [T]) -> [T] {
    return map2<T>(sub)(x, y)
}

function max_slice<T: Number>(x: [T], y: [T]) -> [T] {
    return map2<T>(max_)(x, y)
}

function min_slice<T: Number>(x: [T], y: [T]) -> [T] {
    return map2<T>(min_)(x, y)
}

// mulLow for integers
function mul_slice<T: Number>(x: [T], y: [T]) -> [T] {
    return map2<T>(mul)(x, y)
}

function div_slice<T: Number>(x: [T], y: [T]) -> [T] {
    return map2<T>(div)(x, y)
}

function and_slice<T: IntegerValue>(x: [T], y: [T]) -> [T] {
    return map2<T>(and_also)(x, y)
}

function and_not_slice<T: IntegerValue>(x: [T], y: [T]) -> [T] {
    return map2<T>(and_not_i)(x, y)
}

function or_slice<T: IntegerValue>(x: [T], y: [T]) -> [T] {
    return map2<T>(or_i)(x, y)
}

function or_not_slice<T: IntegerValue>(x: [T], y: [T]) -> [T] {
    return map2<T>(or_not_i)(x, y)
}

function xor_slice<T: IntegerValue>(x: [T], y: [T]) -> [T] {
    return map2<T>(xor_i)(x, y)
}

function less_slice<T: Number>(x: [T], y: [T]) -> [int64] {
    return map_compare<T>(less)(x, y)
}

function less_equal_slice<T: Number>(x: [T], y: [T]) -> [int64] {
    return map_compare<T>(less_equal)(x, y)
}

function greater_slice<T: Number>(x: [T], y: [T]) -> [int64] {
    return map_compare<T>(greater)(x, y)
}

function greater_equal_slice<T: Number>(x: [T], y: [T]) -> [int64] {
    return map_compare<T>(greater_equal)(x, y)
}

function equal_slice<T: Number>(x: [T], y: [T]) -> [int64] {
    return map_compare<T>(equal)(x, y)
}

function not_equal_slice<T: Number>(x: [T], y: [T]) -> [int64] {
    return map_compare<T>(not_equal)(x, y)
}

function is_nan_slice<T: FloatValue>(x: [T]) -> [int64] {
    return map1<T>(function(x: T) -> int64 {
        if is_nan(x) {
            return -1
        }
        return 0
    })(x)
}

function ceil_slice<T: FloatValue>(x: [T]) -> [T] {
    return map1<T>(ceil)(x)
}

function floor_slice<T: FloatValue>(x: [T]) -> [T] {
    return map1<T>(floor)(x)
}

function not_slice<T: IntegerValue>(x: [T]) -> [T] {
    return map1<T>(negate)(x)
}

function round_slice<T: FloatValue>(x: [T]) -> [T] {
    return map1<T>(round)(x)
}

// lanewise_slice is the common helper for interleave, deinterleave, and transpose
// simulations. It handles lane computation, allocation, and iteration.
// laneBits is the lane size in bits (128 for NEON/x86 128-bit, 0 for whole-input/SVE).
// hi selects the half-lane offset (offHalf = 0 or half, for interleave hi/lo).
// odd selects the single-element offset (offOne = 0 or 1, for deinterleave/transpose odd/even).
// body receives (out, x, y, base, i, half, offHalf, offOne) for each pair within each lane
// and performs the operation-specific element assignment.
function lanewise_slice<T: Number>(lane_bits: integer, hi: boolean, odd: boolean, body: ([T], [T], [T], integer, integer, integer, integer, integer) -> unit) -> ([T], [T]) -> [T] {
    return function(x: [T], y: [T]) -> [T] {
        let mutable lane = lane_bits / (8 * (unsafe::sizeof(x[0]) as integer))
        if lane == 0 or lane > x.length() {
            lane = x.length()
        }
        let half = lane / 2
        let mutable off_half = 0
        if hi {
            off_half = half
        }
        let mutable off_one = 0
        if odd {
            off_one = 1
        }
        let out = ([T])::with_length(x.length())
        {
            let mutable base = 0
            while base < x.length() {
                {
                    let mutable i = 0
                    while i < half {
                        body(out, x, y, base, i, half, off_half, off_one)
                        i += 1
                    }
                }
                base += lane
            }
        }
        return out
    }
}

function interleave_slice<T: Number>(lane_bits: integer, hi: boolean) -> ([T], [T]) -> [T] {
    return lanewise_slice(lane_bits, hi, false, function(mutable out: [T], x: [T], y: [T], base: integer, i: integer, half: integer, off_half: integer, _: integer) {
        out[base + 2 * i] = x[base + off_half + i]
        out[base + 2 * i + 1] = y[base + off_half + i]
    })
}

function deinterleave_slice<T: Number>(lane_bits: integer, odd: boolean) -> ([T], [T]) -> [T] {
    return lanewise_slice(lane_bits, false, odd, function(mutable out: [T], x: [T], y: [T], base: integer, i: integer, half: integer, _: integer, off_one: integer) {
        out[base + i] = x[base + 2 * i + off_one]
        out[base + half + i] = y[base + 2 * i + off_one]
    })
}

function transpose_slice<T: Number>(lane_bits: integer, odd: boolean) -> ([T], [T]) -> [T] {
    return lanewise_slice(lane_bits, false, odd, function(mutable out: [T], x: [T], y: [T], base: integer, i: integer, half: integer, _: integer, off_one: integer) {
        out[base + 2 * i] = x[base + 2 * i + off_one]
        out[base + 2 * i + 1] = y[base + 2 * i + off_one]
    })
}

function sqrt_slice<T: FloatValue>(x: [T]) -> [T] {
    return map1<T>(sqrt)(x)
}

function trunc_slice<T: FloatValue>(x: [T]) -> [T] {
    return map1<T>(trunc)(x)
}

function ima_slice<T: IntegerValue>(x: [T], y: [T], z: [T]) -> [T] {
    return map3<T>(ima)(x, y, z)
}

function fma_slice<T: FloatValue>(x: [T], y: [T], z: [T]) -> [T] {
    return map3<T>(fma)(x, y, z)
}

// reduce_slice reduces x using fn as the combining operation.
function reduce_slice<T: Number>(x: [T], fn: (T, T) -> T) -> T {
    let mutable acc = x[0]
    for v in x[1..] {
        acc = fn(acc, v)
    }
    return acc
}

function sat_to_int8<T: IntegerValue>(x: T) -> int8 {
    let m: int8 = -128
    let m_1: int8 = 127
    if m_1 as T < m as T {
        panic("bad input type")
    }
    if x < m as T {
        return m
    }
    if x > m_1 as T {
        return m_1
    }
    return x as int8
}

function sat_to_uint8<T: IntegerValue>(x: T) -> uint8 {
    let m: uint8 = 255
    if m as T < 0 {
        panic("bad input type")
    }
    if x < 0 {
        return 0
    }
    if x > m as T {
        return m
    }
    return x as uint8
}

function sat_to_int16<T: IntegerValue>(x: T) -> int16 {
    let m: int16 = -32768
    let m_1: int16 = 32767
    if m_1 as T < m as T {
        panic("bad input type")
    }
    if x < m as T {
        return m
    }
    if x > m_1 as T {
        return m_1
    }
    return x as int16
}

function sat_to_uint16<T: IntegerValue>(x: T) -> uint16 {
    let m: uint16 = 65535
    if m as T < 0 {
        panic("bad input type")
    }
    if x < 0 {
        return 0
    }
    if x > m as T {
        return m
    }
    return x as uint16
}

function sat_to_int32<T: IntegerValue>(x: T) -> int32 {
    let m: int32 = -1 << 31
    let m_1: int32 = (1 << 31) - 1
    if m_1 as T < m as T {
        panic("bad input type")
    }
    if x < m as T {
        return m
    }
    if x > m_1 as T {
        return m_1
    }
    return x as int32
}

function sat_to_uint32<T: IntegerValue>(x: T) -> uint32 {
    let m: uint32 = (1 << 32) - 1
    if m as T < 0 {
        panic("bad input type")
    }
    if x < 0 {
        return 0
    }
    if x > m as T {
        return m
    }
    return x as uint32
}

// shift_amount extracts the signed shift amount from the least significant byte of s.
// ARM64 SSHL/USHL use only bits [7:0] of the shift amount element, sign-extended.
function shift_amount<T: IntegerValue>(s: T) -> int8 {
    return s as uint8 as int8
}

// shift_by shifts x by signed amount: positive = left, negative = right.
function shift_by<T: IntegerValue>(x: T, amt: int8) -> T {
    let a = amt as integer
    if a > 0 {
        return x << (a as uint)
    }
    if a < 0 {
        return x >> ((-a) as uint)
    }
    return x
}

// shift_saturating_signed shifts x by signed amount with signed saturation on overflow.
function shift_saturating_signed<T: Signed>(x: T, amt: int8) -> T {
    let a = amt as integer
    if a > 0 {
        let r = x << (a as uint)
        if r >> (a as uint) != x {
            let bits = (unsafe::sizeof(x) as uint) * 8
            if x >= 0 {
                return ~(0 as T) ^ ((1 as T) << (bits - 1))
            }
            return (1 as T) << (bits - 1)
        }
        return r
    }
    if a < 0 {
        return x >> ((-a) as uint)
    }
    return x
}

// shift_saturating_unsigned shifts x by signed amount with unsigned saturation on overflow.
function shift_saturating_unsigned<T: Unsigned>(x: T, amt: int8) -> T {
    let a = amt as integer
    if a > 0 {
        let r = x << (a as uint)
        if r >> (a as uint) != x {
            return ~(0 as T)
        }
        return r
    }
    if a < 0 {
        return x >> ((-a) as uint)
    }
    return x
}

// shift_slice applies shiftBy element-wise using same-type slices.
function shift_slice<T: IntegerValue>(x: [T], y: [T]) -> [T] {
    return map2(function(a: T, b: T) -> T {
        return shift_by(a, shift_amount(b))
    })(x, y)
}

// shift_mixed_slice applies shiftBy element-wise using mixed-type slices (unsigned data, signed amounts).
function shift_mixed_slice<D: IntegerValue, S: IntegerValue>(x: [D], y: [S]) -> [D] {
    let mutable r = ([D])::with_length(x.length())
    for i in 0..<r.length() {
        r[i] = shift_by(x[i], shift_amount(y[i]))
    }
    return r
}

// shift_saturating_signed_slice applies saturating shift element-wise (same-type).
function shift_saturating_signed_slice<T: Signed>(x: [T], y: [T]) -> [T] {
    return map2(function(a: T, b: T) -> T {
        return shift_saturating_signed(a, shift_amount(b))
    })(x, y)
}

// shift_saturating_unsigned_slice applies saturating shift element-wise (mixed-type).
function shift_saturating_unsigned_slice<D: Unsigned, S: IntegerValue>(x: [D], y: [S]) -> [D] {
    let mutable r = ([D])::with_length(x.length())
    for i in 0..<r.length() {
        r[i] = shift_saturating_unsigned(x[i], shift_amount(y[i]))
    }
    return r
}

// shift_left_by_const_slice shifts all elements left by constant amount.
function shift_left_by_const_slice<T: IntegerValue>(x: [T], amt: uint64) -> [T] {
    return map1(function(a: T) -> T {
        return a << amt
    })(x)
}

// shift_right_by_const_slice shifts all elements right by constant amount.
// Signed types use arithmetic shift, unsigned types use logical shift.
function shift_right_by_const_slice<T: IntegerValue>(x: [T], amt: uint64) -> [T] {
    return map1(function(a: T) -> T {
        return a >> amt
    })(x)
}

// shift_left_saturating_by_const_slice shifts all elements left by constant amount with signed saturation.
function shift_left_saturating_by_const_slice<T: Signed>(x: [T], amt: uint64) -> [T] {
    return map1(function(a: T) -> T {
        return shift_saturating_signed(a, amt as int8)
    })(x)
}

// shift_left_saturating_u_by_const_slice shifts all elements left by constant amount with unsigned saturation.
function shift_left_saturating_u_by_const_slice<T: Unsigned>(x: [T], amt: uint64) -> [T] {
    return map1(function(a: T) -> T {
        return shift_saturating_unsigned(a, amt as int8)
    })(x)
}

// shift_all_left_slice shifts all elements left by the same amount.
function shift_all_left_slice<T: IntegerValue>(x: [T], amt: uint64) -> [T] {
    return map1(function(a: T) -> T {
        return a << amt
    })(x)
}

// shift_all_right_slice shifts all elements right by the same amount.
// Signed types use arithmetic shift, unsigned types use logical shift.
function shift_all_right_slice<T: IntegerValue>(x: [T], amt: uint64) -> [T] {
    return map1(function(a: T) -> T {
        return a >> amt
    })(x)
}

function float_to_int32_arm64<T: FloatValue>(x: T) -> int32 {
    if x != x {
        return 0
    }
    if x >= math::MAX_INT32 {
        return math::MAX_INT32
    }
    if x < math::MIN_INT32 {
        return math::MIN_INT32
    }
    return x as int32
}

function float_to_int64_arm64<T: FloatValue>(x: T) -> int64 {
    if x != x {
        return 0
    }
    if x >= math::MAX_INT64 {
        return math::MAX_INT64
    }
    if x < math::MIN_INT64 {
        return math::MIN_INT64
    }
    return x as int64
}

function float_to_uint32_arm64<T: FloatValue>(x: T) -> uint32 {
    if x != x or x < 0 {
        return 0
    }
    if x >= math::MAX_UINT32 {
        return math::MAX_UINT32
    }
    return x as uint32
}

function float_to_uint64_arm64<T: FloatValue>(x: T) -> uint64 {
    if x != x or x < 0 {
        return 0
    }
    if x >= math::MAX_UINT64 {
        return math::MAX_UINT64
    }
    return x as uint64
}
