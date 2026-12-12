module std.math

import std.platform.c

// Package math provides basic constants and mathematical functions.
//
// Source: golang/go @ 24e8bc0b481ecbe03dd253834fb1621796b4ce0c src/math/
//         (const.go, bits.go, abs.go, floor.go, copysign.go, signbit.go,
//          sqrt.go, cbrt.go, pow.go, exp.go, log.go, trig.go, hyperbolics.go,
//          atan2.go, hypot.go, mod.go, remainder.go, dim.go, frexp.go,
//          ldexp.go, modf.go, erf.go, gamma.go, nextafter.go, logb.go, fma.go)
// API map:
//   E Pi Phi Sqrt2 SqrtE SqrtPi SqrtPhi Ln2 Log2E Ln10 Log10E   -> same spellings
//   MaxFloat32 SmallestNonzeroFloat32 MaxFloat64 SmallestNonzeroFloat64 -> same
//   MaxInt* MinInt* MaxUint*                                    -> same
//   Abs Sqrt Cbrt Pow Pow10 Exp Exp2 Expm1 Log Log10 Log2 Log1p
//     Sin Cos Tan Asin Acos Atan Atan2 Sinh Cosh Tanh
//     Asinh Acosh Atanh Hypot Mod Remainder Max Min Dim
//     Ceil Floor Trunc Round RoundToEven Copysign Signbit
//     Inf NaN IsNaN IsInf
//     Frexp Ldexp Modf
//     Erf Erfc Gamma Lgamma
//     Float64bits Float64frombits
//     Nextafter Logb Ilogb FMA                              -> snake_case
// Deviations:
//   * All host math lives in std.platform.c; this package only wraps it, so
//     the floating-point kernels are the C library's (Go documents that its
//     math package does not guarantee bit-identical results across
//     architectures either).
//   * Go returns (float64, int) from Frexp and (int, float64) from Modf; X
//     has no tuples, so those return result classes (math_FrexpResult,
//     math_ModfResult).
//   * The Float32/float32-specific entry points (Float32bits, Float32frombits,
//     the *32 bit limit helpers) are deferred: the toolchain has no float32
//     cast yet (DEFERRED.md).
//   * The special-function families not listed above (Bessel J0..Yn, Lgamma's
//     sign pair, Tan/Atan kernels ported in Go) are deferred to the C library
//     wrappers only where one exists (erf, erfc, gamma, lgamma); the rest are
//     listed in DEFERRED.md.

// ---- constants ------------------------------------------------------------

export const math_E: float = 2.71828182845904523536028747135266249775724709369995957496696763
export const math_Pi: float = 3.14159265358979323846264338327950288419716939937510582097494459
export const math_Phi: float = 1.61803398874989484820458683436563811772030917980576286213544862

export const math_Sqrt2: float = 1.41421356237309504880168872420969807856967187537694807317667974
export const math_SqrtE: float = 1.64872127070012814684865078781416357165377610071014801157507931
export const math_SqrtPi: float = 1.77245385090551602729816748334114518279754945612238712821380779
export const math_SqrtPhi: float = 1.27201964951406896425242246173749149171560804184009624861664038

export const math_Ln2: float = 0.693147180559945309417232121458176568075500134360255254120680009
export const math_Log2E: float = 1.442695040888963407359924681001892137426645954152985934135449407
export const math_Ln10: float = 2.30258509299404568401799145468436420760110148862877297603332790
export const math_Log10E: float = 0.434294481903251827651128918916605082294397005803666566114453783

export const math_MaxFloat32: float = 3.40282346638528859811704183484516925440e+38
export const math_SmallestNonzeroFloat32: float = 1.401298464324817070923729583289916131280e-45
export const math_MaxFloat64: float = 1.79769313486231570814527423731704356798070e+308
export const math_SmallestNonzeroFloat64: float = 4.9406564584124654417656879286822137236505980e-324

export const math_MaxInt: integer = 9223372036854775807
export const math_MinInt: integer = (0 - 9223372036854775807) - 1
export const math_MaxInt8: integer = 127
export const math_MinInt8: integer = -128
export const math_MaxInt16: integer = 32767
export const math_MinInt16: integer = -32768
export const math_MaxInt32: integer = 2147483647
export const math_MinInt32: integer = -2147483648
export const math_MaxInt64: integer = 9223372036854775807
export const math_MinInt64: integer = (0 - 9223372036854775807) - 1
export const math_MaxUint8: integer = 255
export const math_MaxUint16: integer = 65535
export const math_MaxUint32: integer = 4294967295

// ---- bit access -----------------------------------------------------------

export function math_float64bits(f: float) -> integer {
    let bits: integer = 0
    c.memcpy(address_of(bits), address_of(f), 8)
    return bits
}

export function math_float64frombits(bits: integer) -> float {
    let f = 0.0
    c.memcpy(address_of(f), address_of(bits), 8)
    return f
}

// math_se32 sign-extends a 32-bit C int stored in a 64-bit slot (frexp writes
// a 32-bit exponent).
function math_se32(v: integer) -> integer {
    let low = v & 4294967295
    let hi = (low >> 16) & 65535
    return low - (hi & 32768) * 131072
}

// ---- special values -------------------------------------------------------

export function math_inf(sign: integer) -> float {
    if sign >= 0 {
        return math_float64frombits(0x7FF0000000000000)
    }
    return math_float64frombits(0 - 0x0010000000000000)
}

export function math_nan() -> float {
    return math_float64frombits(0x7FF8000000000001)
}

// IsNaN reports whether f is an IEEE 754 "not-a-number" value.
//
// Go writes this as f != f.  xllvm lowers != on floats to an ordered
// comparison, so NaN != NaN yields false there; test the exponent and
// mantissa bits directly instead (this is Go's source-level meaning).
export function math_is_nan(f: float) -> boolean {
    let bits = math_float64bits(f) & 9223372036854775807
    return bits > 9218868437227405312
}

export function math_is_inf(f: float, sign: integer) -> boolean {
    if sign == 0 {
        f = math_abs(f)
    } else if sign < 0 {
        f = 0.0 - f
    }
    return f > math_MaxFloat64
}

export function math_signbit(x: float) -> boolean {
    return math_float64bits(x) < 0
}

// ---- basic operations -----------------------------------------------------

export function math_abs(x: float) -> float {
    return c.fabs(x)
}

export function math_copysign(f: float, sign: float) -> float {
    return c.copysign(f, sign)
}

export function math_ceil(x: float) -> float {
    return c.ceil(x)
}

export function math_floor(x: float) -> float {
    return c.floor(x)
}

export function math_trunc(x: float) -> float {
    return c.trunc(x)
}

export function math_round(x: float) -> float {
    return c.round(x)
}

// RoundToEven returns the nearest integer, rounding ties to even.
export function math_round_to_even(x: float) -> float {
    let t = math_trunc(x)
    let odd = c.remainder(t, 2.0) != 0.0
    let d = math_abs(x - t)
    if d > 0.5 || (d == 0.5 && odd) {
        return t + math_copysign(1.0, x)
    }
    return t
}

export function math_max(x: float, y: float) -> float {
    if math_is_nan(x) || math_is_nan(y) {
        return math_nan()
    }
    if x == 0.0 && x == y {
        if math_signbit(x) {
            return y
        }
        return x
    }
    if x > y {
        return x
    }
    return y
}

export function math_min(x: float, y: float) -> float {
    if math_is_nan(x) || math_is_nan(y) {
        return math_nan()
    }
    if x == 0.0 && x == y {
        if math_signbit(x) {
            return x
        }
        return y
    }
    if x < y {
        return x
    }
    return y
}

// Dim returns max(x-y, 0).
export function math_dim(x: float, y: float) -> float {
    return math_max(x - y, 0.0)
}

// ---- powers and roots -----------------------------------------------------

export function math_sqrt(x: float) -> float {
    return c.sqrt(x)
}

export function math_cbrt(x: float) -> float {
    return c.cbrt(x)
}

export function math_pow(x: float, y: float) -> float {
    return c.pow(x, y)
}

export function math_pow10(n: integer) -> float {
    return c.pow(10.0, n as float)
}

// ---- exponential and logarithmic ------------------------------------------

export function math_exp(x: float) -> float {
    return c.exp(x)
}

export function math_exp2(x: float) -> float {
    return c.exp2(x)
}

export function math_expm1(x: float) -> float {
    return c.expm1(x)
}

export function math_log(x: float) -> float {
    return c.log(x)
}

export function math_log10(x: float) -> float {
    return c.log10(x)
}

export function math_log2(x: float) -> float {
    return c.log2(x)
}

export function math_log1p(x: float) -> float {
    return c.log1p(x)
}

// ---- trigonometry ---------------------------------------------------------

export function math_sin(x: float) -> float {
    return c.sin(x)
}

export function math_cos(x: float) -> float {
    return c.cos(x)
}

export function math_tan(x: float) -> float {
    return c.tan(x)
}

export function math_asin(x: float) -> float {
    return c.asin(x)
}

export function math_acos(x: float) -> float {
    return c.acos(x)
}

export function math_atan(x: float) -> float {
    return c.atan(x)
}

export function math_atan2(y: float, x: float) -> float {
    return c.atan2(y, x)
}

export function math_sinh(x: float) -> float {
    return c.sinh(x)
}

export function math_cosh(x: float) -> float {
    return c.cosh(x)
}

export function math_tanh(x: float) -> float {
    return c.tanh(x)
}

export function math_asinh(x: float) -> float {
    return c.asinh(x)
}

export function math_acosh(x: float) -> float {
    return c.acosh(x)
}

export function math_atanh(x: float) -> float {
    return c.atanh(x)
}

export function math_hypot(p: float, q: float) -> float {
    return c.hypot(p, q)
}

// ---- modular arithmetic ---------------------------------------------------

// Mod returns the floating-point remainder of x/y (sign follows x).
export function math_mod(x: float, y: float) -> float {
    return c.fmod(x, y)
}

// Remainder returns the IEEE 754 5.1 remainder of x/y (round-to-even quotient).
export function math_remainder(x: float, y: float) -> float {
    return c.remainder(x, y)
}

export function math_nextafter(x: float, y: float) -> float {
    return c.nextafter(x, y)
}

export function math_logb(x: float) -> float {
    return c.logb(x)
}

export function math_ilogb(x: float) -> integer {
    return c.ilogb(x)
}

export function math_fma(x: float, y: float, z: float) -> float {
    return c.fma(x, y, z)
}

// ---- decomposition --------------------------------------------------------

export class math_FrexpResult {
    public let mutable frac: float
    public let mutable exp: integer
    public new(frac: float, exp: integer) {
        this.frac = frac
        this.exp = exp
    }
}

// Frexp breaks f into a normalized fraction and a power of two:
// f = frac * 2**exp, with 0.5 <= |frac| < 1 for finite non-zero f.
export function math_frexp(f: float) -> math_FrexpResult {
    let e: integer = 0
    let frac = c.frexp(f, address_of(e))
    return math_FrexpResult(frac, math_se32(e))
}

// Ldexp is the inverse of Frexp: it returns frac * 2**exp.
export function math_ldexp(frac: float, exp: integer) -> float {
    return c.ldexp(frac, exp)
}

export class math_ModfResult {
    public let mutable int_part: float
    public let mutable frac: float
    public new(int_part: float, frac: float) {
        this.int_part = int_part
        this.frac = frac
    }
}

// Modf returns integer and fractional floating-point numbers that sum to f.
// Both values have the same sign as f.
export function math_modf(f: float) -> math_ModfResult {
    let ip = 0.0
    let fp = c.modf(f, address_of(ip))
    return math_ModfResult(ip, fp)
}

// ---- special functions ----------------------------------------------------

export function math_erf(x: float) -> float {
    return c.erf(x)
}

export function math_erfc(x: float) -> float {
    return c.erfc(x)
}

export function math_gamma(x: float) -> float {
    return c.tgamma(x)
}

export function math_lgamma(x: float) -> float {
    return c.lgamma(x)
}
