// X standard library: software double-double 128-bit float helpers (module f128x)
//
// X has no native 128-bit float.  F128 is a double-double pair (hi, lo) with
// about 106 bits of significand: addition/subtraction use TwoSum/QuickTwoSum,
// multiplication uses TwoProd via math.mul_add, division and square root use
// iterative residual refinement.  Transcendental functions delegate to
// double-precision math on the high component (documented reduced accuracy).
// Conversions to/from X float are exact in the double range.

module f128x

import bits
import bytes
import int128
import math
import numbers

record F128 {
    hi: float,
    lo: float,
}

function f128x_from_float(value: float) -> F128 {
    return F128(hi: value, lo: 0.0)
}

function f128x_to_float(value: F128) -> float {
    return value.hi
}

function f128x_to_f64(value: F128) -> float {
    return value.hi
}

function f128x_from_f64(value: float) -> F128 {
    return f128x_from_float(value)
}

function f128x_to_f32(value: F128) -> float {
    return value.hi
}

function f128x_from_f32(value: float) -> F128 {
    return f128x_from_float(value)
}

function f128x_split(value: float) -> (float, float) {
    let p = value * 134217729.0
    let big = p - (p - value)
    let small = value - big
    return (big, small)
}

function f128x_two_prod(a: float, b: float) -> (float, float) {
    let p = a * b
    let err = math.mul_add(a, b, 0.0 - p)
    return (p, err)
}

function f128x_quick_two_sum(a: float, b: float) -> (float, float) {
    let s = a + b
    let err = b - (s - a)
    return (s, err)
}

function f128x_two_sum(a: float, b: float) -> (float, float) {
    let s = a + b
    let bb = s - a
    let err = (a - (s - bb)) + (b - bb)
    return (s, err)
}

function f128x_add(a: F128, b: F128) -> F128 {
    let (s, e) = f128x_two_sum(a.hi, b.hi)
    let lo_sum = e + a.lo + b.lo
    let (hi, lo) = f128x_quick_two_sum(s, lo_sum)
    return F128(hi: hi, lo: lo)
}

function f128x_sub(a: F128, b: F128) -> F128 {
    return f128x_add(a, f128x_neg(b))
}

function f128x_neg(a: F128) -> F128 {
    let sign_mask = 0 - 9223372036854775807 - 1
    return F128(
        hi: math.from_bits(math.to_bits(a.hi) ^ sign_mask),
        lo: math.from_bits(math.to_bits(a.lo) ^ sign_mask))
}

function f128x_abs(a: F128) -> F128 {
    if a.hi < 0.0 or (a.hi == 0.0 and math.to_bits(a.hi) < 0) then {
        return f128x_neg(a)
    }
    return a
}

function f128x_mul(a: F128, b: F128) -> F128 {
    let (p, e) = f128x_two_prod(a.hi, b.hi)
    let e2 = e + (a.hi * b.lo + a.lo * b.hi)
    let (hi, lo) = f128x_quick_two_sum(p, e2)
    return F128(hi: hi, lo: lo)
}

function f128x_div(a: F128, b: F128) -> F128 {
    let q1 = a.hi / b.hi
    let r1 = f128x_sub(a, f128x_mul(b, F128(hi: q1, lo: 0.0)))
    let q2 = r1.hi / b.hi
    let r2 = f128x_sub(r1, f128x_mul(b, F128(hi: q2, lo: 0.0)))
    let q3 = r2.hi / b.hi
    let (s, e) = f128x_quick_two_sum(q1, q2)
    let (hi, lo) = f128x_quick_two_sum(s, e + q3)
    return F128(hi: hi, lo: lo)
}

function f128x_sqrt(a: F128) -> F128 {
    if a.hi < 0.0 then { return F128(hi: math.NAN, lo: 0.0) }
    if a.hi == 0.0 then { return a }
    let q = math.sqrt(a.hi)
    let r = f128x_sub(a, f128x_mul(F128(hi: q, lo: 0.0), F128(hi: q, lo: 0.0)))
    let corr = r.hi / (2.0 * q)
    let (hi, lo) = f128x_quick_two_sum(q, corr)
    return F128(hi: hi, lo: lo)
}

function f128x_cmp(a: F128, b: F128) -> integer {
    if a.hi < b.hi then { return -1 }
    if a.hi > b.hi then { return 1 }
    if a.lo < b.lo then { return -1 }
    if a.lo > b.lo then { return 1 }
    return 0
}

function f128x_is_nan(a: F128) -> boolean { return math.is_nan(a.hi) }
function f128x_is_infinite(a: F128) -> boolean { return math.is_infinite(a.hi) }
function f128x_is_finite(a: F128) -> boolean { return math.is_finite(a.hi) }
function f128x_is_normal(a: F128) -> boolean { return math.is_normal(a.hi) }
function f128x_is_subnormal(a: F128) -> boolean { return math.is_subnormal(a.hi) }
function f128x_is_sign_negative(a: F128) -> boolean { return math.is_sign_negative(a.hi) }
function f128x_is_sign_positive(a: F128) -> boolean { return math.is_sign_positive(a.hi) }
function f128x_classify(a: F128) -> integer { return numbers.fp_category(a.hi) }

function f128x_zero() -> F128 { return F128(hi: 0.0, lo: 0.0) }
function f128x_one() -> F128 { return F128(hi: 1.0, lo: 0.0) }
function f128x_infinity() -> F128 { return F128(hi: math.INFINITY, lo: 0.0) }
function f128x_neg_infinity() -> F128 { return F128(hi: math.NEG_INFINITY, lo: 0.0) }
function f128x_nan() -> F128 { return F128(hi: math.NAN, lo: 0.0) }
function f128x_epsilon() -> F128 { return F128(hi: 1.9259299443872359e-34, lo: 0.0) }
function f128x_max_value() -> F128 { return F128(hi: 1.7976931348623157e308, lo: 0.0) }
function f128x_min_value() -> F128 { return F128(hi: 0.0 - 1.7976931348623157e308, lo: 0.0) }
function f128x_min_positive() -> F128 { return F128(hi: 2.2250738585072014e-308, lo: 0.0) }
function f128x_value_bits() -> integer { return 128 }
function f128x_value_digits() -> integer { return 34 }
function f128x_value_mantissa_digits() -> integer { return 113 }
function f128x_value_radix() -> integer { return 2 }
function f128x_value_max_exp() -> integer { return 16383 }
function f128x_value_min_exp() -> integer { return -16382 }
function f128x_value_max_10_exp() -> integer { return 4932 }
function f128x_value_min_10_exp() -> integer { return -4931 }

function f128x_copysign(a: F128, b: F128) -> F128 {
    let sign_a = math.to_bits(a.hi) < 0
    let sign_b = math.to_bits(b.hi) < 0
    if sign_a == sign_b then { return a }
    return f128x_neg(a)
}

function f128x_unary(a: F128, op: function(float) -> float) -> F128 {
    return F128(hi: op(a.hi), lo: 0.0)
}

function f128x_binary(a: F128, b: F128, op: function(float, float) -> float) -> F128 {
    return F128(hi: op(a.hi, b.hi), lo: 0.0)
}

function f128x_mul_add(a: F128, b: F128, c: F128) -> F128 { return f128x_add(f128x_mul(a, b), c) }
function f128x_recip(a: F128) -> F128 { return f128x_div(f128x_one(), a) }
function f128x_powi(a: F128, exponent: integer) -> F128 {
    let mutable result = f128x_one()
    let mutable base = a
    let mutable e = exponent
    if e < 0 then {
        base = f128x_div(f128x_one(), base)
        e = 0 - e
    }
    while e > 0 {
        if (e & 1) == 1 then { result = f128x_mul(result, base) }
        e = e >> 1
        if e > 0 then { base = f128x_mul(base, base) }
    }
    return result
}
function f128x_powf(a: F128, b: F128) -> F128 { return f128x_binary(a, b, function(x: float, y: float) -> float { return math.pow(x, y) }) }
function f128x_rem_euclid(a: F128, b: F128) -> F128 {
    let q = f128x_div(a, b)
    let r = f128x_sub(a, f128x_mul(b, F128(hi: math.floor(q.hi), lo: 0.0)))
    if r.hi < 0.0 then { return f128x_add(r, f128x_abs(b)) }
    return r
}
function f128x_div_euclid(a: F128, b: F128) -> F128 {
    let q = f128x_div(a, b)
    if b.hi < 0.0 then { return F128(hi: math.ceil(q.hi), lo: 0.0) }
    return F128(hi: math.floor(q.hi), lo: 0.0)
}
function f128x_floor(a: F128) -> F128 { return f128x_unary(a, function(x: float) -> float { return math.floor(x) }) }
function f128x_ceil(a: F128) -> F128 { return f128x_unary(a, function(x: float) -> float { return math.ceil(x) }) }
function f128x_round(a: F128) -> F128 { return f128x_unary(a, function(x: float) -> float { return math.round(x) }) }
function f128x_round_ties_even(a: F128) -> F128 { return f128x_unary(a, function(x: float) -> float { return math.round_ties_even(x) }) }
function f128x_trunc(a: F128) -> F128 { return f128x_unary(a, function(x: float) -> float { return math.trunc(x) }) }
function f128x_fract(a: F128) -> F128 { return f128x_sub(a, F128(hi: math.trunc(a.hi), lo: 0.0)) }
function f128x_signum(a: F128) -> F128 {
    if a.hi == 0.0 then { return a }
    return f128x_copysign(f128x_one(), a)
}
function f128x_to_int_unchecked(a: F128) -> integer { return a.hi as integer }
function f128x_midpoint(a: F128, b: F128) -> F128 { return f128x_mul(f128x_add(a, b), F128(hi: 0.5, lo: 0.0)) }
function f128x_total_cmp(a: F128, b: F128) -> integer {
    let c = math.total_cmp(a.hi, b.hi)
    if c != 0 then { return c }
    return math.total_cmp(a.lo, b.lo)
}
function f128x_next_up(a: F128) -> F128 {
    return F128(hi: math.next_up(a.hi), lo: a.lo)
}
function f128x_next_down(a: F128) -> F128 {
    return F128(hi: math.next_down(a.hi), lo: a.lo)
}
function f128x_sin(a: F128) -> F128 { return f128x_unary(a, function(x: float) -> float { return math.sin(x) }) }
function f128x_cos(a: F128) -> F128 { return f128x_unary(a, function(x: float) -> float { return math.cos(x) }) }
function f128x_tan(a: F128) -> F128 { return f128x_unary(a, function(x: float) -> float { return math.tan(x) }) }
function f128x_asin(a: F128) -> F128 { return f128x_unary(a, function(x: float) -> float { return math.asin(x) }) }
function f128x_acos(a: F128) -> F128 { return f128x_unary(a, function(x: float) -> float { return math.acos(x) }) }
function f128x_atan(a: F128) -> F128 { return f128x_unary(a, function(x: float) -> float { return math.atan(x) }) }
function f128x_atan2(a: F128, b: F128) -> F128 { return f128x_binary(a, b, function(x: float, y: float) -> float { return math.atan2(x, y) }) }
function f128x_sinh(a: F128) -> F128 { return f128x_unary(a, function(x: float) -> float { return math.sinh(x) }) }
function f128x_cosh(a: F128) -> F128 { return f128x_unary(a, function(x: float) -> float { return math.cosh(x) }) }
function f128x_tanh(a: F128) -> F128 { return f128x_unary(a, function(x: float) -> float { return math.tanh(x) }) }
function f128x_asinh(a: F128) -> F128 { return f128x_unary(a, function(x: float) -> float { return math.asinh(x) }) }
function f128x_acosh(a: F128) -> F128 { return f128x_unary(a, function(x: float) -> float { return math.acosh(x) }) }
function f128x_atanh(a: F128) -> F128 { return f128x_unary(a, function(x: float) -> float { return math.atanh(x) }) }
function f128x_cbrt(a: F128) -> F128 { return f128x_unary(a, function(x: float) -> float { return math.cbrt(x) }) }
function f128x_exp(a: F128) -> F128 { return f128x_unary(a, function(x: float) -> float { return math.exp(x) }) }
function f128x_exp2(a: F128) -> F128 { return f128x_unary(a, function(x: float) -> float { return math.exp2(x) }) }
function f128x_exp_m1(a: F128) -> F128 { return f128x_unary(a, function(x: float) -> float { return math.expm1(x) }) }
function f128x_ln(a: F128) -> F128 { return f128x_unary(a, function(x: float) -> float { return math.log(x) }) }
function f128x_ln_1p(a: F128) -> F128 { return f128x_unary(a, function(x: float) -> float { return math.log1p(x) }) }
function f128x_log(a: F128) -> F128 { return f128x_unary(a, function(x: float) -> float { return math.log(x) }) }
function f128x_log2(a: F128) -> F128 { return f128x_unary(a, function(x: float) -> float { return math.log2(x) }) }
function f128x_log10(a: F128) -> F128 { return f128x_unary(a, function(x: float) -> float { return math.log10(x) }) }
function f128x_erf(a: F128) -> F128 { return f128x_unary(a, function(x: float) -> float { return math.erf(x) }) }
function f128x_erfc(a: F128) -> F128 { return f128x_unary(a, function(x: float) -> float { return math.erfc(x) }) }
function f128x_gamma(a: F128) -> F128 { return f128x_unary(a, function(x: float) -> float { return math.tgamma(x) }) }
function f128x_ln_gamma(a: F128) -> F128 { return f128x_unary(a, function(x: float) -> float { return math.lgamma(x) }) }
function f128x_to_degrees(a: F128) -> F128 { return f128x_unary(a, function(x: float) -> float { return math.to_degrees(x) }) }
function f128x_to_radians(a: F128) -> F128 { return f128x_unary(a, function(x: float) -> float { return math.to_radians(x) }) }
function f128x_hypot(a: F128, b: F128) -> F128 { return f128x_binary(a, b, function(x: float, y: float) -> float { return math.hypot(x, y) }) }
function f128x_algebraic_add(a: F128, b: F128) -> F128 { return f128x_add(a, b) }
function f128x_algebraic_sub(a: F128, b: F128) -> F128 { return f128x_sub(a, b) }
function f128x_algebraic_mul(a: F128, b: F128) -> F128 { return f128x_mul(a, b) }
function f128x_algebraic_div(a: F128, b: F128) -> F128 { return f128x_div(a, b) }
function f128x_algebraic_rem(a: F128, b: F128) -> F128 {
    let q = f128x_div(a, b)
    return f128x_sub(a, f128x_mul(b, F128(hi: math.trunc(q.hi), lo: 0.0)))
}

function f128x_max(a: F128, b: F128) -> F128 {
    if f128x_cmp(a, b) >= 0 then { return a }
    return b
}

function f128x_min(a: F128, b: F128) -> F128 {
    if f128x_cmp(a, b) <= 0 then { return a }
    return b
}

function f128x_maximum(a: F128, b: F128) -> F128 {
    if math.is_nan(a.hi) then { return b }
    if math.is_nan(b.hi) then { return a }
    return f128x_max(a, b)
}

function f128x_minimum(a: F128, b: F128) -> F128 {
    if math.is_nan(a.hi) then { return b }
    if math.is_nan(b.hi) then { return a }
    return f128x_min(a, b)
}

function f128x_clamp(a: F128, lo: F128, hi: F128) -> F128 {
    if f128x_cmp(a, lo) < 0 then { return lo }
    if f128x_cmp(a, hi) > 0 then { return hi }
    return a
}

function f128x_clamp_magnitude(a: F128, lo: F128, hi: F128) -> F128 {
    return f128x_clamp(f128x_abs(a), f128x_abs(lo), f128x_abs(hi))
}

function f128x_sin_cos(a: F128) -> (F128, F128) {
    let (s, c) = math.sincos(a.hi)
    return (F128(hi: s, lo: 0.0), F128(hi: c, lo: 0.0))
}

function f128x_max_exact_integer() -> F128 { return F128(hi: 9007199254740992.0, lo: 0.0) }
function f128x_min_exact_integer() -> F128 { return F128(hi: 0.0 - 9007199254740992.0, lo: 0.0) }

// ---- IEEE 754 binary128 bit-pattern views (double-double precision) ----
// The F128 double-double significand holds 106 bits; these helpers encode
// and decode the IEEE binary128 layout for values in the f64 exponent range
// (normal binary128 range covers all double-double values, subnormal and
// out-of-f64-range values round to zero/infinity as documented).

function f128x_exponent_mask() -> Int128 {
    return int128.make(0, 0, 0, 2147418112)
}

function f128x_mantissa_mask() -> Int128 {
    return int128.make(4294967295, 4294967295, 4294967295, 65535)
}

function f128x_sign_mask() -> Int128 {
    return int128.make(0, 0, 0, 2147483648)
}

function f128x_from_bits(bits: Int128) -> F128 {
    let sign_bit = (bits.l3 & 2147483648) != 0
    let exp = (bits.l3 >> 16) & 32767
    let l3_mant = bits.l3 & 65535
    let high = (l3_mant << 37) + (bits.l2 << 5) + ((bits.l1 >> 27) & 31)
    let low = ((bits.l1 & 134217727) << 32) + bits.l0
    if exp == 32767 then {
        let mutable mut_hi = math.NAN
        if high == 0 and low == 0 then { mut_hi = math.INFINITY }
        let hi = mut_hi
        if sign_bit then { return F128(hi: 0.0 - hi, lo: 0.0) }
        return F128(hi: hi, lo: 0.0)
    }
    if exp == 0 then {
        // binary128 subnormals are below the f64 subnormal range, so the
        // double-double representation rounds them to zero.
        if sign_bit then { return F128(hi: math.from_bits(0 - 9223372036854775807 - 1), lo: 0.0) }
        return F128(hi: 0.0, lo: 0.0)
    }
    let e = exp - 16383
    let hi = math.ldexp(1.0 + math.ldexp(high as float, -53), e)
    let lo = math.ldexp(low as float, e - 112)
    if sign_bit then { return F128(hi: 0.0 - hi, lo: 0.0 - lo) }
    return F128(hi: hi, lo: lo)
}

function f128x_to_bits(value: F128) -> Int128 {
    let sign_bit = math.to_bits(value.hi) < 0
    let mutable mut_sign_word = 0
    if sign_bit then { mut_sign_word = 2147483648 }
    let sign_word = mut_sign_word
    let mutable mut_a0 = value.hi
    let mutable mut_b0 = value.lo
    if sign_bit then {
        mut_a0 = 0.0 - value.hi
        mut_b0 = 0.0 - value.lo
    }
    let a = mut_a0
    let b = mut_b0
    if math.is_nan(a) or math.is_nan(b) then {
        return int128.make(0, 0, 0, (32767 << 16) | 32768 | sign_word)
    }
    if math.is_infinite(a) then {
        return int128.make(0, 0, 0, (32767 << 16) | sign_word)
    }
    if a == 0.0 and b == 0.0 then {
        return int128.make(0, 0, 0, sign_word)
    }
    let mutable mut_a = a
    let mutable mut_b = b
    if mut_a == 0.0 then {
        mut_a = mut_b
        mut_b = 0.0
    }
    let (frac, exp2) = math.frexp(mut_a)
    let e = exp2 - 1
    let a_norm = math.ldexp(mut_a, 0 - e)
    let b_norm = math.ldexp(mut_b, 0 - e)
    let top52 = ((a_norm - 1.0) * 4503599627370496.0) as integer
    let res_i = math.ldexp(b_norm, 112) as integer
    let mant = int128.add(int128.shl(int128.from_u64(top52), 60), int128.from_i64(res_i))
    let exp_field = e + 16383
    if exp_field <= 0 then { return int128.make(0, 0, 0, sign_word) }
    if exp_field >= 32767 then {
        return int128.make(0, 0, 0, (32767 << 16) | sign_word)
    }
    let head = int128.make(0, 0, 0, (exp_field << 16) | sign_word)
    return int128.or(head, mant)
}

function f128x_from_be_bytes(data: Bytes) -> F128 {
    return f128x_from_bits(int128.from_be_bytes(data))
}

function f128x_from_le_bytes(data: Bytes) -> F128 {
    return f128x_from_bits(int128.from_le_bytes(data))
}

function f128x_from_ne_bytes(data: Bytes) -> F128 {
    return f128x_from_bits(int128.from_ne_bytes(data))
}

function f128x_to_be_bytes(value: F128) -> Bytes {
    return int128.to_be_bytes(f128x_to_bits(value))
}

function f128x_to_le_bytes(value: F128) -> Bytes {
    return int128.to_le_bytes(f128x_to_bits(value))
}

function f128x_to_ne_bytes(value: F128) -> Bytes {
    return int128.to_ne_bytes(f128x_to_bits(value))
}
