// X standard library: software IEEE 754 binary16 (f16) arithmetic (module f16x)
//
// X floats are 64-bit doubles.  F16 stores the 16-bit binary16 bit pattern
// and conversions implement round-to-nearest-even, subnormals, inf and NaN.
// Arithmetic/comparison functions convert operands to double, apply the
// operation and round the result back to binary16, matching IEEE half
// semantics for the normal range and subnormals.

module f16x

import bits
import bytes
import math
import numbers
import errors

record F16 {
    bits: integer,
}

constant F16X_BITS = 16
constant F16X_DIGITS = 3
constant F16X_MANTISSA_DIGITS = 11
constant F16X_RADIX = 2
constant F16X_MAX_EXP = 16
constant F16X_MIN_EXP = -13
constant F16X_MAX_10_EXP = 4
constant F16X_MIN_10_EXP = -4
constant F16X_SIGN_MASK = 32768
constant F16X_EXPONENT_MASK = 31744
constant F16X_MANTISSA_MASK = 1023
constant F16X_EPSILON = 0.0009765625
constant F16X_MIN_POSITIVE = 0.00006103515625
constant F16X_MAX = 65504.0

function f16x_from_bits(bits: integer) -> F16 {
    return F16(bits: bits & 65535)
}

function f16x_to_bits(value: F16) -> integer {
    return value.bits & 65535
}

// ---- constant constructors ----

function f16x_zero() -> F16 { return F16(bits: 0) }
function f16x_neg_zero() -> F16 { return F16(bits: 32768) }
function f16x_one() -> F16 { return F16(bits: 15360) }
function f16x_neg_one() -> F16 { return F16(bits: 48128) }
function f16x_infinity() -> F16 { return F16(bits: 31744) }
function f16x_neg_infinity() -> F16 { return F16(bits: 64512) }
function f16x_nan() -> F16 { return F16(bits: 32256) }
function f16x_max_value() -> F16 { return F16(bits: 31743) }
function f16x_min_value() -> F16 { return F16(bits: 64511) }
function f16x_min_positive() -> F16 { return F16(bits: 1024) }
function f16x_epsilon() -> F16 { return F16(bits: 512) }
function f16x_true_min() -> F16 { return F16(bits: 1) }
function f16x_min_exact_integer() -> F16 { return f16x_neg_infinity() }
function f16x_max_exact_integer() -> F16 { return F16(bits: 31743) }
function f16x_value_bits() -> integer { return 16 }
function f16x_value_digits() -> integer { return 3 }
function f16x_value_mantissa_digits() -> integer { return 11 }
function f16x_value_radix() -> integer { return 2 }
function f16x_value_max_exp() -> integer { return 16 }
function f16x_value_min_exp() -> integer { return -13 }
function f16x_value_max_10_exp() -> integer { return 4 }
function f16x_value_min_10_exp() -> integer { return -4 }

// ---- conversions ----

function f16x_to_float(value: F16) -> float {
    let b = value.bits & 65535
    let sign = b >= 32768
    let exp = (b >> 10) & 31
    let frac = b & 1023
    let mutable result = 0.0
    if exp == 31 then {
        if frac != 0 then {
            result = math.NAN
        } else if sign then {
            result = math.INFINITY * -1.0
        } else {
            result = math.INFINITY
        }
    } else if exp == 0 then {
        if frac == 0 then {
            if sign then { result = -0.0 } else { result = 0.0 }
        } else {
            result = math.ldexp(frac as float, -24)
            if sign then { result = -result }
        }
    } else {
        result = math.ldexp(1024.0 + (frac as float), exp - 25)
        if sign then { result = -result }
    }
    return result
}

function f16x_from_float(value: float) -> F16 {
    if math.is_nan(value) then { return F16(bits: 32256) }
    let mutable sign_bit = 0
    if math.to_bits(value) < 0 then { sign_bit = 32768 }
    let ax = math.abs(value)
    if ax == 0.0 then { return F16(bits: sign_bit) }
    if math.is_infinite(ax) then { return F16(bits: sign_bit | 31744) }
    let wide = math.to_bits(ax)
    let exp = (wide >> 52) & 2047
    let mant = wide & 4503599627370495
    let e = exp - 1023
    if e > 15 then {
        return F16(bits: sign_bit | 31744)
    }
    if e >= -14 then {
        let sig = 4503599627370496 | mant
        let mutable q = sig >> 42
        let rem = sig & 4398046511103
        let half = 2199023255552
        if rem > half then {
            q = q + 1
        } else if rem == half and (q & 1) == 1 then {
            q = q + 1
        }
        let mutable half_exp = e + 15
        if q >= 2048 then {
            q = q - 2048
            half_exp = half_exp + 1
        }
        if half_exp >= 31 then {
            return F16(bits: sign_bit | 31744)
        }
        return F16(bits: sign_bit | (half_exp << 10) | (q & 1023))
    }
    // subnormal range
    let scaled = ax * 16777216.0
    let base = math.floor(scaled)
    let diff = scaled - base
    let mutable m = base as integer
    if diff > 0.5 then {
        m = m + 1
    } else if diff == 0.5 and (m & 1) == 1 then {
        m = m + 1
    }
    if m <= 0 then { return F16(bits: sign_bit) }
    if m >= 1024 then {
        return F16(bits: sign_bit | m)
    }
    return F16(bits: sign_bit | m)
}

function f16x_to_f32(value: F16) -> float {
    return f16x_to_float(value)
}

function f16x_to_f64(value: F16) -> float {
    return f16x_to_float(value)
}

function f16x_from_f32(value: float) -> F16 {
    return f16x_from_float(value)
}

function f16x_from_f64(value: float) -> F16 {
    return f16x_from_float(value)
}

function f16x_to_int_unchecked(value: F16) -> integer {
    return f16x_to_float(value) as integer
}

// ---- classification ----

function f16x_is_nan(value: F16) -> boolean {
    let b = value.bits & 65535
    return ((b >> 10) & 31) == 31 and (b & 1023) != 0
}

function f16x_is_infinite(value: F16) -> boolean {
    let b = value.bits & 65535
    return ((b >> 10) & 31) == 31 and (b & 1023) == 0
}

function f16x_is_finite(value: F16) -> boolean {
    return ((value.bits >> 10) & 31) != 31
}

function f16x_is_normal(value: F16) -> boolean {
    let exp = (value.bits >> 10) & 31
    return exp != 0 and exp != 31
}

function f16x_is_subnormal(value: F16) -> boolean {
    let b = value.bits & 65535
    return ((b >> 10) & 31) == 0 and (b & 1023) != 0
}

function f16x_is_zero(value: F16) -> boolean {
    return (value.bits & 32767) == 0
}

function f16x_is_sign_negative(value: F16) -> boolean {
    return (value.bits & 32768) != 0
}

function f16x_is_sign_positive(value: F16) -> boolean {
    return (value.bits & 32768) == 0
}

function f16x_classify(value: F16) -> integer {
    return numbers.fp_category(f16x_to_float(value))
}

// ---- arithmetic ----

function f16x_neg(value: F16) -> F16 {
    return F16(bits: (value.bits & 65535) ^ 32768)
}

function f16x_abs(value: F16) -> F16 {
    return F16(bits: value.bits & 32767)
}

function f16x_add(a: F16, b: F16) -> F16 {
    return f16x_from_float(f16x_to_float(a) + f16x_to_float(b))
}

function f16x_sub(a: F16, b: F16) -> F16 {
    return f16x_from_float(f16x_to_float(a) - f16x_to_float(b))
}

function f16x_mul(a: F16, b: F16) -> F16 {
    return f16x_from_float(f16x_to_float(a) * f16x_to_float(b))
}

function f16x_div(a: F16, b: F16) -> F16 {
    return f16x_from_float(f16x_to_float(a) / f16x_to_float(b))
}

function f16x_rem(a: F16, b: F16) -> F16 {
    return f16x_from_float(math.fmod(f16x_to_float(a), f16x_to_float(b)))
}

function f16x_copysign(a: F16, b: F16) -> F16 {
    return F16(bits: (a.bits & 32767) | (b.bits & 32768))
}

function f16x_min(a: F16, b: F16) -> F16 {
    let fa = f16x_to_float(a)
    let fb = f16x_to_float(b)
    if math.is_nan(fa) then { return b }
    if math.is_nan(fb) then { return a }
    if fa <= fb then { return a }
    return b
}

function f16x_max(a: F16, b: F16) -> F16 {
    let fa = f16x_to_float(a)
    let fb = f16x_to_float(b)
    if math.is_nan(fa) then { return b }
    if math.is_nan(fb) then { return a }
    if fa >= fb then { return a }
    return b
}

function f16x_maximum(a: F16, b: F16) -> F16 {
    let fa = f16x_to_float(a)
    let fb = f16x_to_float(b)
    if math.is_nan(fa) then { return a }
    if math.is_nan(fb) then { return b }
    return f16x_from_float(math.maximum(fa, fb))
}

function f16x_minimum(a: F16, b: F16) -> F16 {
    let fa = f16x_to_float(a)
    let fb = f16x_to_float(b)
    if math.is_nan(fa) then { return a }
    if math.is_nan(fb) then { return b }
    return f16x_from_float(math.minimum(fa, fb))
}

function f16x_clamp(value: F16, lo: F16, hi: F16) -> F16 {
    if f16x_to_float(value) < f16x_to_float(lo) then { return lo }
    if f16x_to_float(value) > f16x_to_float(hi) then { return hi }
    return value
}

function f16x_clamp_magnitude(value: F16, lo: F16, hi: F16) -> F16 {
    return f16x_clamp(value, f16x_abs(lo), f16x_abs(hi))
}

function f16x_mul_add(a: F16, b: F16, c: F16) -> F16 {
    return f16x_from_float(math.mul_add(f16x_to_float(a), f16x_to_float(b), f16x_to_float(c)))
}

function f16x_sqrt(value: F16) -> F16 {
    return f16x_from_float(math.sqrt(f16x_to_float(value)))
}

function f16x_ceil(value: F16) -> F16 { return f16x_from_float(math.ceil(f16x_to_float(value))) }
function f16x_floor(value: F16) -> F16 { return f16x_from_float(math.floor(f16x_to_float(value))) }
function f16x_round(value: F16) -> F16 { return f16x_from_float(math.round(f16x_to_float(value))) }
function f16x_round_ties_even(value: F16) -> F16 { return f16x_from_float(math.round_ties_even(f16x_to_float(value))) }
function f16x_trunc(value: F16) -> F16 { return f16x_from_float(math.trunc(f16x_to_float(value))) }
function f16x_fract(value: F16) -> F16 { return f16x_from_float(math.fract(f16x_to_float(value))) }
function f16x_recip(value: F16) -> F16 { return f16x_from_float(math.recip(f16x_to_float(value))) }
function f16x_signum(value: F16) -> F16 { if f16x_is_zero(value) then { return value }
    return f16x_copysign(f16x_one(), value) }
function f16x_powi(value: F16, exponent: integer) -> F16 { return f16x_from_float(math.pown(f16x_to_float(value), exponent)) }
function f16x_powf(value: F16, exponent: F16) -> F16 { return f16x_from_float(math.pow(f16x_to_float(value), f16x_to_float(exponent))) }
function f16x_rem_euclid(value: F16, divisor: F16) -> F16 { return f16x_from_float(math.rem_euclid(f16x_to_float(value), f16x_to_float(divisor))) }
function f16x_div_euclid(value: F16, divisor: F16) -> F16 { return f16x_from_float(math.div_euclid(f16x_to_float(value), f16x_to_float(divisor))) }
function f16x_midpoint(a: F16, b: F16) -> F16 { return f16x_from_float(math.midpoint(f16x_to_float(a), f16x_to_float(b))) }
function f16x_total_cmp(a: F16, b: F16) -> integer { return math.total_cmp(f16x_to_float(a), f16x_to_float(b)) }

function f16x_unary(value: F16, op: function(float) -> float) -> F16 {
    return f16x_from_float(op(f16x_to_float(value)))
}

function f16x_binary(a: F16, b: F16, op: function(float, float) -> float) -> F16 {
    return f16x_from_float(op(f16x_to_float(a), f16x_to_float(b)))
}

function f16x_sin(v: F16) -> F16 { return f16x_unary(v, function(x: float) -> float { return math.sin(x) }) }
function f16x_cos(v: F16) -> F16 { return f16x_unary(v, function(x: float) -> float { return math.cos(x) }) }
function f16x_tan(v: F16) -> F16 { return f16x_unary(v, function(x: float) -> float { return math.tan(x) }) }
function f16x_asin(v: F16) -> F16 { return f16x_unary(v, function(x: float) -> float { return math.asin(x) }) }
function f16x_acos(v: F16) -> F16 { return f16x_unary(v, function(x: float) -> float { return math.acos(x) }) }
function f16x_atan(v: F16) -> F16 { return f16x_unary(v, function(x: float) -> float { return math.atan(x) }) }
function f16x_sinh(v: F16) -> F16 { return f16x_unary(v, function(x: float) -> float { return math.sinh(x) }) }
function f16x_cosh(v: F16) -> F16 { return f16x_unary(v, function(x: float) -> float { return math.cosh(x) }) }
function f16x_tanh(v: F16) -> F16 { return f16x_unary(v, function(x: float) -> float { return math.tanh(x) }) }
function f16x_asinh(v: F16) -> F16 { return f16x_unary(v, function(x: float) -> float { return math.asinh(x) }) }
function f16x_acosh(v: F16) -> F16 { return f16x_unary(v, function(x: float) -> float { return math.acosh(x) }) }
function f16x_atanh(v: F16) -> F16 { return f16x_unary(v, function(x: float) -> float { return math.atanh(x) }) }
function f16x_cbrt(v: F16) -> F16 { return f16x_unary(v, function(x: float) -> float { return math.cbrt(x) }) }
function f16x_exp(v: F16) -> F16 { return f16x_unary(v, function(x: float) -> float { return math.exp(x) }) }
function f16x_exp2(v: F16) -> F16 { return f16x_unary(v, function(x: float) -> float { return math.exp2(x) }) }
function f16x_exp_m1(v: F16) -> F16 { return f16x_unary(v, function(x: float) -> float { return math.expm1(x) }) }
function f16x_ln(v: F16) -> F16 { return f16x_unary(v, function(x: float) -> float { return math.log(x) }) }
function f16x_ln_1p(v: F16) -> F16 { return f16x_unary(v, function(x: float) -> float { return math.log1p(x) }) }
function f16x_log(v: F16) -> F16 { return f16x_unary(v, function(x: float) -> float { return math.log(x) }) }
function f16x_log2(v: F16) -> F16 { return f16x_unary(v, function(x: float) -> float { return math.log2(x) }) }
function f16x_log10(v: F16) -> F16 { return f16x_unary(v, function(x: float) -> float { return math.log10(x) }) }
function f16x_erf(v: F16) -> F16 { return f16x_unary(v, function(x: float) -> float { return math.erf(x) }) }
function f16x_erfc(v: F16) -> F16 { return f16x_unary(v, function(x: float) -> float { return math.erfc(x) }) }
function f16x_gamma(v: F16) -> F16 { return f16x_unary(v, function(x: float) -> float { return math.tgamma(x) }) }
function f16x_ln_gamma(v: F16) -> F16 { return f16x_unary(v, function(x: float) -> float { return math.lgamma(x) }) }
function f16x_to_degrees(v: F16) -> F16 { return f16x_unary(v, function(x: float) -> float { return math.to_degrees(x) }) }
function f16x_to_radians(v: F16) -> F16 { return f16x_unary(v, function(x: float) -> float { return math.to_radians(x) }) }
function f16x_atan2(a: F16, b: F16) -> F16 { return f16x_binary(a, b, function(x: float, y: float) -> float { return math.atan2(x, y) }) }
function f16x_hypot(a: F16, b: F16) -> F16 { return f16x_binary(a, b, function(x: float, y: float) -> float { return math.hypot(x, y) }) }
function f16x_sin_cos(v: F16) -> (F16, F16) {
    let (s, c) = math.sincos(f16x_to_float(v))
    return (f16x_from_float(s), f16x_from_float(c))
}
function f16x_next_up(v: F16) -> F16 {
    let bits_v = v.bits & 65535
    if f16x_is_nan(v) or bits_v == 31744 then { return v }
    if bits_v == 64512 then { return F16(bits: 64511) }
    if bits_v == 32768 then { return F16(bits: 1) }
    if (bits_v & 32768) == 0 then { return F16(bits: bits_v + 1) }
    return F16(bits: bits_v - 1)
}
function f16x_next_down(v: F16) -> F16 {
    return f16x_neg(f16x_next_up(f16x_neg(v)))
}
function f16x_algebraic_add(a: F16, b: F16) -> F16 { return f16x_add(a, b) }
function f16x_algebraic_sub(a: F16, b: F16) -> F16 { return f16x_sub(a, b) }
function f16x_algebraic_mul(a: F16, b: F16) -> F16 { return f16x_mul(a, b) }
function f16x_algebraic_div(a: F16, b: F16) -> F16 { return f16x_div(a, b) }
function f16x_algebraic_rem(a: F16, b: F16) -> F16 { return f16x_rem(a, b) }

// ---- byte conversions ----

function f16x_byte_at(data: Bytes, index: integer) -> integer {
    when bytes.get(data, index) is {
        Option.some(value: v) => { return v }
        Option.none => { errors.panic("f16x: byte index out of range") }
    }
}

function f16x_to_le_bytes(value: F16) -> Bytes {
    let out = bytes.new(2)
    let b = value.bits & 65535
    bytes.append(out, b & 255)
    bytes.append(out, (b >> 8) & 255)
    return out
}

function f16x_to_be_bytes(value: F16) -> Bytes {
    let out = bytes.new(2)
    let b = value.bits & 65535
    bytes.append(out, (b >> 8) & 255)
    bytes.append(out, b & 255)
    return out
}

function f16x_to_ne_bytes(value: F16) -> Bytes {
    return f16x_to_le_bytes(value)
}

function f16x_from_le_bytes(data: Bytes) -> F16 {
    let lo = f16x_byte_at(data, 0)
    let hi = f16x_byte_at(data, 1)
    return F16(bits: lo | (hi << 8))
}

function f16x_from_be_bytes(data: Bytes) -> F16 {
    let hi = f16x_byte_at(data, 0)
    let lo = f16x_byte_at(data, 1)
    return F16(bits: lo | (hi << 8))
}

function f16x_from_ne_bytes(data: Bytes) -> F16 {
    return f16x_from_le_bytes(data)
}
