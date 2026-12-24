// X standard library: complex numbers (module complex)
//
// Complex values are pairs of X floats.  The module provides the C23
// <complex.h> and Go math/cmplx style operations without relying on the
// platform C complex type.

module complex


import math
import limits

record Complex {
    real: float,
    imaginary: float,
}

function complex_new(real: float, imaginary: float) -> Complex {
    return Complex(real: real, imaginary: imaginary)
}

function complex_zero() -> Complex {
    return Complex(real: 0.0, imaginary: 0.0)
}

function complex_one() -> Complex {
    return Complex(real: 1.0, imaginary: 0.0)
}

function complex_i() -> Complex {
    return Complex(real: 0.0, imaginary: 1.0)
}

function complex_real(value: Complex) -> float {
    return value.real
}

function complex_imaginary(value: Complex) -> float {
    return value.imaginary
}

function complex_imag(value: Complex) -> float {
    return value.imaginary
}

function complex_re(value: Complex) -> float {
    return value.real
}

function complex_add(a: Complex, b: Complex) -> Complex {
    return Complex(real: a.real + b.real, imaginary: a.imaginary + b.imaginary)
}

function complex_sub(a: Complex, b: Complex) -> Complex {
    return Complex(real: a.real - b.real, imaginary: a.imaginary - b.imaginary)
}

function complex_mul(a: Complex, b: Complex) -> Complex {
    return Complex(
        real: a.real * b.real - a.imaginary * b.imaginary,
        imaginary: a.real * b.imaginary + a.imaginary * b.real)
}

function complex_scale(a: Complex, factor: float) -> Complex {
    return Complex(real: a.real * factor, imaginary: a.imaginary * factor)
}

function complex_mul_add(a: Complex, b: Complex, c: Complex) -> Complex {
    return complex_add(complex_mul(a, b), c)
}

// Complex division using Smith's scaling algorithm so intermediate products
// do not overflow or underflow for extreme magnitudes (C99 / Go cmplx).
function complex_div(a: Complex, b: Complex) -> Complex {
    let br = b.real
    let bi = b.imaginary
    if abs(br) >= abs(bi) then {
        if br == 0.0 then {
            return Complex(real: math.nan(), imaginary: math.nan())
        }
        let ratio = bi / br
        let denominator = br + bi * ratio
        return Complex(
            real: (a.real + a.imaginary * ratio) / denominator,
            imaginary: (a.imaginary - a.real * ratio) / denominator)
    }
    let ratio = br / bi
    let denominator = bi + br * ratio
    return Complex(
        real: (a.real * ratio + a.imaginary) / denominator,
        imaginary: (a.imaginary * ratio - a.real) / denominator)
}

function complex_negate(a: Complex) -> Complex {
    return Complex(real: -a.real, imaginary: -a.imaginary)
}

function complex_conjugate(a: Complex) -> Complex {
    return Complex(real: a.real, imaginary: -a.imaginary)
}

function complex_abs(a: Complex) -> float {
    return math.hypot(a.real, a.imaginary)
}

function complex_arg(a: Complex) -> float {
    return math.atan2(a.imaginary, a.real)
}

function complex_phase(a: Complex) -> float {
    return complex_arg(a)
}

// C99/C23 cproj and Go cmplx (legacy) projection: an infinite operand (even
// when the other component is NaN) projects to positive infinity with a zero
// imaginary part.
function complex_proj(a: Complex) -> Complex {
    if math.is_infinite(a.real) or math.is_infinite(a.imaginary) then {
        return Complex(real: math.inf(1), imaginary: 0.0)
    }
    return a
}

function complex_is_nan(a: Complex) -> boolean {
    return math.is_nan(a.real) or math.is_nan(a.imaginary)
}

function complex_is_infinite(a: Complex) -> boolean {
    return math.is_infinite(a.real) or math.is_infinite(a.imaginary)
}

function complex_inf() -> Complex {
    return Complex(real: math.inf(1), imaginary: math.inf(1))
}

function complex_nan() -> Complex {
    return Complex(real: math.nan(), imaginary: math.nan())
}

function complex_polar(magnitude: float, angle: float) -> Complex {
    return Complex(real: magnitude * math.cos(angle), imaginary: magnitude * math.sin(angle))
}

function complex_rect(magnitude: float, angle: float) -> Complex {
    return complex_polar(magnitude, angle)
}

function complex_exp(a: Complex) -> Complex {
    let magnitude = math.exp(a.real)
    return Complex(real: magnitude * math.cos(a.imaginary), imaginary: magnitude * math.sin(a.imaginary))
}

function complex_log(a: Complex) -> Complex {
    return Complex(real: math.log(complex_abs(a)), imaginary: complex_arg(a))
}

function complex_log10(a: Complex) -> Complex {
    let value = complex_log(a)
    let divisor = math.log(10.0)
    return Complex(real: value.real / divisor, imaginary: value.imaginary / divisor)
}

function complex_sqrt(a: Complex) -> Complex {
    let magnitude = complex_abs(a)
    if magnitude == 0.0 then {
        return Complex(real: 0.0, imaginary: 0.0)
    }
    let real_part = math.sqrt((magnitude + a.real) / 2.0)
    let imaginary_part = math.sqrt((magnitude - a.real) / 2.0)
    if a.imaginary < 0.0 then {
        return Complex(real: real_part, imaginary: -imaginary_part)
    }
    return Complex(real: real_part, imaginary: imaginary_part)
}

function complex_pow(a: Complex, b: Complex) -> Complex {
    if a.real == 0.0 and a.imaginary == 0.0 then {
        if b.real == 0.0 and b.imaginary == 0.0 then {
            return complex_one()
        }
        return complex_zero()
    }
    return complex_exp(complex_mul(b, complex_log(a)))
}

function complex_sin(a: Complex) -> Complex {
    return Complex(
        real: math.sin(a.real) * math.cosh(a.imaginary),
        imaginary: math.cos(a.real) * math.sinh(a.imaginary))
}

function complex_cos(a: Complex) -> Complex {
    return Complex(
        real: math.cos(a.real) * math.cosh(a.imaginary),
        imaginary: -math.sin(a.real) * math.sinh(a.imaginary))
}

function complex_tan(a: Complex) -> Complex {
    return complex_div(complex_sin(a), complex_cos(a))
}

function complex_cot(a: Complex) -> Complex {
    return complex_div(complex_cos(a), complex_sin(a))
}

function complex_sinh(a: Complex) -> Complex {
    return Complex(
        real: math.sinh(a.real) * math.cos(a.imaginary),
        imaginary: math.cosh(a.real) * math.sin(a.imaginary))
}

function complex_cosh(a: Complex) -> Complex {
    return Complex(
        real: math.cosh(a.real) * math.cos(a.imaginary),
        imaginary: math.sinh(a.real) * math.sin(a.imaginary))
}

function complex_tanh(a: Complex) -> Complex {
    return complex_div(complex_sinh(a), complex_cosh(a))
}

function complex_asin(a: Complex) -> Complex {
    let iz = Complex(real: -a.imaginary, imaginary: a.real)
    let root = complex_sqrt(complex_sub(complex_one(), complex_mul(a, a)))
    let inside = complex_log(complex_add(iz, root))
    return Complex(real: inside.imaginary, imaginary: -inside.real)
}

function complex_acos(a: Complex) -> Complex {
    let value = complex_asin(a)
    return Complex(real: 1.5707963267948966 - value.real, imaginary: -value.imaginary)
}

// atan(z) = (log(1 + i z) - log(1 - i z)) / (2 i), which reduces to
// (atan2(2*re, 1 - re^2 - im^2) + i * atanh(2*im / (1 + re^2 + im^2))).
function complex_atan(a: Complex) -> Complex {
    let x = a.real
    let y = a.imaginary
    let denominator = 1.0 - x * x - y * y
    let real_part = 0.5 * math.atan2(2.0 * x, denominator)
    let imaginary_part = 0.5 * math.atanh(2.0 * y / (1.0 + x * x + y * y))
    return Complex(real: real_part, imaginary: imaginary_part)
}

function complex_asinh(a: Complex) -> Complex {
    let root = complex_sqrt(complex_add(complex_mul(a, a), complex_one()))
    return complex_log(complex_add(a, root))
}

function complex_acosh(a: Complex) -> Complex {
    let root = complex_sqrt(complex_sub(complex_mul(a, a), complex_one()))
    return complex_log(complex_add(a, root))
}

function complex_atanh(a: Complex) -> Complex {
    let numerator = complex_add(complex_one(), a)
    let denominator = complex_sub(complex_one(), a)
    let value = complex_log(complex_div(numerator, denominator))
    return Complex(real: value.real * 0.5, imaginary: value.imaginary * 0.5)
}

function complex_mul_real(a: Complex, factor: float) -> Complex {
    return complex_scale(a, factor)
}

function complex_div_real(a: Complex, divisor: float) -> Complex {
    return Complex(real: a.real / divisor, imaginary: a.imaginary / divisor)
}

function complex_equals(a: Complex, b: Complex) -> boolean {
    return a.real == b.real and a.imaginary == b.imaginary
}

function complex_from_real(real: float) -> Complex {
    return Complex(real: real, imaginary: 0.0)
}

function complex_from_imaginary(imaginary: float) -> Complex {
    return Complex(real: 0.0, imaginary: imaginary)
}

function complex_conj(value: Complex) -> Complex {
    return complex_conjugate(value)
}

function complex_is_zero(value: Complex) -> boolean {
    return value.real == 0.0 and value.imaginary == 0.0
}

function complex_is_finite(value: Complex) -> boolean {
    return math.is_finite(value.real) and math.is_finite(value.imaginary)
}

function complex_is_real(value: Complex) -> boolean {
    return value.imaginary == 0.0
}

function complex_norm_sqr(value: Complex) -> float {
    return value.real * value.real + value.imaginary * value.imaginary
}

function complex_abs_squared(value: Complex) -> float {
    return complex_norm_sqr(value)
}

function complex_equals_close(a: Complex, b: Complex, tolerance: float) -> boolean {
    if tolerance < 0.0 then {
        _runtime_fail("complex.equals_close: tolerance must not be negative")
    }
    if a.real == b.real and a.imaginary == b.imaginary then {
        return true
    }
    if math.is_nan(tolerance) then {
        return false
    }
    return complex_abs(complex_sub(a, b)) <= tolerance
}

function complex_reciprocal(value: Complex) -> Complex {
    return complex_div(complex_one(), value)
}

function complex_add_real(value: Complex, real: float) -> Complex {
    return Complex(real: value.real + real, imaginary: value.imaginary)
}

function complex_sub_real(value: Complex, real: float) -> Complex {
    return Complex(real: value.real - real, imaginary: value.imaginary)
}

function complex_pow_real(value: Complex, exponent: float) -> Complex {
    return complex_pow(value, complex_from_real(exponent))
}

function complex_powf(value: Complex, exponent: float) -> Complex {
    return complex_pow_real(value, exponent)
}

function complex_log_base(value: Complex, base: float) -> Complex {
    if base <= 0.0 or base == 1.0 then {
        return complex_nan()
    }
    let logarithm = complex_log(value)
    let divisor = math.log(base)
    return Complex(real: logarithm.real / divisor, imaginary: logarithm.imaginary / divisor)
}

function complex_nth_root(value: Complex, n: integer) -> Complex {
    if n <= 0 then {
        _runtime_fail("complex.nth_root: n must be positive")
    }
    if n == 1 then {
        return value
    }
    let magnitude = complex_abs(value)
    if magnitude == 0.0 then {
        return complex_zero()
    }
    let root_magnitude = math.rootn(magnitude, n)
    let angle = complex_arg(value) / (n as float)
    return complex_polar(root_magnitude, angle)
}

