// X standard library: mathematical functions and integer arithmetic helpers
// (module math)

module math

import errors
import limits
import bits

constant MATH_PI = 3.141592653589793
constant MATH_E = 2.718281828459045

constant MATH_LN2 = 0.6931471805599453
constant MATH_LN10 = 2.302585092994046
constant MATH_LOG2E = 1.4426950408889634
constant MATH_LOG10E = 0.4342944819032518
constant MATH_LOG2_10 = 3.321928094887362
constant MATH_LOG10_2 = 0.3010299956639812
constant MATH_PHI = 1.618033988749895
constant MATH_SQRT2 = 1.4142135623730951
constant MATH_SQRT3 = 1.7320508075688772
constant MATH_SQRT5 = 2.23606797749979
constant MATH_SQRT1_2 = 0.7071067811865476
constant MATH_TAU = 6.283185307179586
constant MATH_EULER_GAMMA = 0.5772156649015329
constant MATH_GOLDEN_RATIO = 1.618033988749895
constant MATH_FRAC_PI_2 = 1.5707963267948966
constant MATH_FRAC_PI_3 = 1.0471975511965976
constant MATH_FRAC_PI_4 = 0.7853981633974483
constant MATH_FRAC_PI_6 = 0.5235987755982988
constant MATH_FRAC_PI_8 = 0.39269908169872414
constant MATH_FRAC_1_PI = 0.3183098861837907
constant MATH_FRAC_2_PI = 0.6366197723675814
constant MATH_FRAC_2_SQRT_PI = 1.1283791670955126
constant MATH_FRAC_1_SQRT_PI = 0.5641895835477563
constant MATH_FRAC_1_SQRT_2 = 0.7071067811865476
constant MATH_FRAC_1_SQRT_3 = 0.5773502691896258
constant MATH_FRAC_1_SQRT_5 = 0.4472135954999579
constant MATH_FRAC_1_SQRT_2PI = 0.3989422804014327
constant MATH_SQRT_PI = 1.7724538509055159
constant MATH_SQRT_2PI = 2.5066282746310002
constant MATH_INFINITY = 1.7976931348623157e308 * 2.0
constant MATH_NAN = 0.0 / 0.0
constant MATH_NEG_INFINITY = -1.7976931348623157e308 * 2.0
constant MATH_SQRT_E = 1.6487212707001282
constant MATH_SQRT_PHI = 1.272019649514069

function math_sqrt(x: float) -> float {
    return sqrt(x)
}

function math_abs<T>(x: T) -> T {
    return abs(x)
}

// Pure X float rounding helpers.  They use only IEEE binary64 arithmetic and
// exact integer conversions, with no runtime libm primitives.
function math_internal_is_nan(x: float) -> boolean {
    return x != x
}

function math_internal_is_infinite(x: float) -> boolean {
    if x != x then {
        return false
    }
    return x - x != 0.0
}

function math_internal_is_finite(x: float) -> boolean {
    return not math_internal_is_nan(x) and not math_internal_is_infinite(x)
}

function math_internal_negative(x: float) -> boolean {
    if math_internal_is_nan(x) then {
        return false
    }
    if x == 0.0 then {
        return 1.0 / x < 0.0
    }
    return x < 0.0
}

// Floors/ceil/trunc/round work on finite values whose magnitude is below
// 2^52 (binary64 spacing <= 0.5); above that every binary64 value is already
// integral.  The integer part is extracted with exact binary64 subtraction of
// powers of two, avoiding integer casts (casts can raise hardware FE_INEXACT
// and would perturb fenv exception-flag tests).
function math_internal_trunc_magnitude(x: float) -> (float, float, boolean) {
    let mutable magnitude = x
    if magnitude < 0.0 then {
        magnitude = -magnitude
    }
    if magnitude >= 4503599627370496.0 then {
        return (magnitude, 0.0, false)
    }
    let mutable whole = 0.0
    let mutable remainder = magnitude
    let mutable odd = false
    let mutable step = 4503599627370496.0
    while step >= 1.0 {
        if remainder >= step then {
            remainder = remainder - step
            whole = whole + step
            if step == 1.0 then {
                odd = true
            }
        }
        step = step / 2.0
    }
    return (whole, remainder, odd)
}

function math_trunc(x: float) -> float {
    if math_internal_is_nan(x) then {
        return x
    }
    if math_internal_is_infinite(x) or x == 0.0 then {
        return x
    }
    let (whole, remainder, odd) = math_internal_trunc_magnitude(x)
    if x < 0.0 then {
        return -whole
    }
    return whole
}

function math_floor(x: float) -> float {
    if math_internal_is_nan(x) then {
        return x
    }
    if math_internal_is_infinite(x) or x == 0.0 then {
        return x
    }
    let (whole, remainder, odd) = math_internal_trunc_magnitude(x)
    if x < 0.0 then {
        if remainder > 0.0 then {
            return -(whole + 1.0)
        }
        return -whole
    }
    return whole
}

function math_ceil(x: float) -> float {
    if math_internal_is_nan(x) then {
        return x
    }
    if math_internal_is_infinite(x) or x == 0.0 then {
        return x
    }
    let (whole, remainder, odd) = math_internal_trunc_magnitude(x)
    if x < 0.0 then {
        return -whole
    }
    if remainder > 0.0 then {
        return whole + 1.0
    }
    return whole
}

function math_round(x: float) -> float {
    if math_internal_is_nan(x) then {
        return x
    }
    if math_internal_is_infinite(x) or x == 0.0 then {
        return x
    }
    let (whole, remainder, odd) = math_internal_trunc_magnitude(x)
    if x < 0.0 then {
        if remainder >= 0.5 then {
            return -(whole + 1.0)
        }
        return -whole
    }
    if remainder >= 0.5 then {
        return whole + 1.0
    }
    return whole
}

function math_internal_roundeven_pure(x: float) -> float {
    if math_internal_is_nan(x) then {
        return x
    }
    if math_internal_is_infinite(x) or x == 0.0 then {
        return x
    }
    let (whole, remainder, odd) = math_internal_trunc_magnitude(x)
    let mutable round_up = false
    if remainder > 0.5 then {
        round_up = true
    } else if remainder == 0.5 and odd then {
        round_up = true
    }
    if x < 0.0 then {
        if round_up then {
            return -(whole + 1.0)
        }
        return -whole
    }
    if round_up then {
        return whole + 1.0
    }
    return whole
}













function math_is_nan(x: float) -> boolean {
    return math_internal_is_nan(x)
}

function math_is_finite(x: float) -> boolean {
    return math_internal_is_finite(x)
}

function math_is_infinite(x: float) -> boolean {
    return math_internal_is_infinite(x)
}

function math_min<T>(a: T, b: T) -> T {
    if a <= b then {
        return a
    }
    return b
}

function math_max<T>(a: T, b: T) -> T {
    if a >= b then {
        return a
    }
    return b
}

function math_clamp<T>(value: T, low: T, high: T) -> T {
    if low > high then {
        _runtime_fail("math.clamp: low must not be greater than high")
    }
    if value < low then {
        return low
    }
    if value > high then {
        return high
    }
    return value
}

function math_sign(x: float) -> integer {
    if x > 0.0 then {
        return 1
    }
    if x < 0.0 then {
        return -1
    }
    return 0
}

function math_checked_add(a: integer, b: integer) -> Option<integer> {
    if b > 0 and a > limits.INTEGER_MAX - b then {
        return Option.none
    }
    if b < 0 and a < limits.INTEGER_MIN - b then {
        return Option.none
    }
    return Option.some(value: a + b)
}

function math_checked_sub(a: integer, b: integer) -> Option<integer> {
    if b > 0 and a < limits.INTEGER_MIN + b then {
        return Option.none
    }
    if b < 0 and a > limits.INTEGER_MAX + b then {
        return Option.none
    }
    return Option.some(value: a - b)
}

function math_checked_negate(a: integer) -> Option<integer> {
    if a == limits.INTEGER_MIN then {
        return Option.none
    }
    return Option.some(value: -a)
}

function math_checked_mul(a: integer, b: integer) -> Option<integer> {
    if a == 0 or b == 0 then {
        return Option.some(value: 0)
    }
    if a == -1 and b == limits.INTEGER_MIN then {
        return Option.none
    }
    if b == -1 and a == limits.INTEGER_MIN then {
        return Option.none
    }
    if a > 0 then {
        if b > 0 then {
            if a > limits.INTEGER_MAX / b then {
                return Option.none
            }
        } else {
            if b < limits.INTEGER_MIN / a then {
                return Option.none
            }
        }
    } else {
        if b > 0 then {
            if a < limits.INTEGER_MIN / b then {
                return Option.none
            }
        } else {
            if a == limits.INTEGER_MIN or b == limits.INTEGER_MIN then {
                return Option.none
            }
            let positive_b = -b
            let limit = limits.INTEGER_MAX / positive_b
            if a < -limit then {
                return Option.none
            }
        }
    }
    return Option.some(value: a * b)
}

function math_wrapping_add(a: integer, b: integer) -> integer {
    let (result, _carry) = bits_internal_add64(a, b)
    return result
}

function math_wrapping_sub(a: integer, b: integer) -> integer {
    let (result, _borrow) = bits_internal_sub64(a, b)
    return result
}

function math_wrapping_mul(a: integer, b: integer) -> integer {
    let (low, _high) = bits_internal_mul_width(a, b, 64)
    return low
}

function math_wrapping_negate(a: integer) -> integer {
    let (result, _borrow) = bits_internal_sub64(0, a)
    return result
}

function math_saturating_add(a: integer, b: integer) -> integer {
    let result = math_checked_add(a, b)
    when result is {
        Option.some(value: value) => { return value }
        Option.none => {
            if b > 0 then {
                return limits.INTEGER_MAX
            }
            return limits.INTEGER_MIN
        }
    }
}

function math_saturating_sub(a: integer, b: integer) -> integer {
    let result = math_checked_sub(a, b)
    when result is {
        Option.some(value: value) => { return value }
        Option.none => {
            if b > 0 then {
                return limits.INTEGER_MIN
            }
            return limits.INTEGER_MAX
        }
    }
}

function math_saturating_mul(a: integer, b: integer) -> integer {
    let result = math_checked_mul(a, b)
    when result is {
        Option.some(value: value) => { return value }
        Option.none => {
            if (a > 0 and b > 0) or (a < 0 and b < 0) then {
                return limits.INTEGER_MAX
            }
            return limits.INTEGER_MIN
        }
    }
}

function math_saturating_negate(a: integer) -> integer {
    if a == limits.INTEGER_MIN then {
        return limits.INTEGER_MAX
    }
    return -a
}

// ---------------------------------------------------------------- pure X
// IEEE binary64 elementary functions implemented in pure X (range reduction,
// polynomial series, exact scaling via math_ldexp).

constant MATH_PI_2 = 1.5707963267948966
constant MATH_PI_4 = 0.7853981633974483
constant MATH_2_PI = 6.283185307179586

function math_internal_reduce_half_pi(x: float) -> (float, integer) {
    let pio2_hi = 1.57079632673412561417e+00
    let pio2_lo = 6.07710050650619224932e-11
    let inv_pio2 = 0.63661977236758134308
    let k = math_round(x * inv_pio2)
    let ki = k as integer
    let r = ((x - k * pio2_hi) - k * pio2_lo)
    let q = ((ki % 4) + 4) % 4
    return (r, q)
}

function math_internal_sin_poly(x: float) -> float {
    let x2 = x * x
    let s1 = -0.16666666666666666
    let s2 = 0.008333333333333333
    let s3 = -0.0001984126984126984
    let s4 = 2.7557319223985893e-06
    let s5 = -2.505210838544172e-08
    let s6 = 1.6059043836821613e-10
    return x * (1.0 + x2 * (s1 + x2 * (s2 + x2 * (s3 + x2 * (s4 + x2 * (s5 + x2 * s6))))))
}

function math_internal_cos_poly(x: float) -> float {
    let x2 = x * x
    let c1 = -0.5
    let c2 = 0.041666666666666664
    let c3 = -0.001388888888888889
    let c4 = 2.48015873015873e-05
    let c5 = -2.755731922398589e-07
    let c6 = 2.08767569878681e-09
    let c7 = -1.1470745597729725e-11
    return 1.0 + x2 * (c1 + x2 * (c2 + x2 * (c3 + x2 * (c4 + x2 * (c5 + x2 * (c6 + x2 * c7))))))
}

function math_sin(x: float) -> float {
    if math_internal_is_nan(x) or math_internal_is_infinite(x) then {
        return MATH_NAN
    }
    if x == 0.0 then {
        return x
    }
    let (r, q) = math_internal_reduce_half_pi(x)
    if q == 0 then {
        return math_internal_sin_poly(r)
    }
    if q == 1 then {
        return math_internal_cos_poly(r)
    }
    if q == 2 then {
        return -math_internal_sin_poly(r)
    }
    return -math_internal_cos_poly(r)
}

function math_cos(x: float) -> float {
    if math_internal_is_nan(x) or math_internal_is_infinite(x) then {
        return MATH_NAN
    }
    if x == 0.0 then {
        return 1.0
    }
    let (r, q) = math_internal_reduce_half_pi(x)
    if q == 0 then {
        return math_internal_cos_poly(r)
    }
    if q == 1 then {
        return -math_internal_sin_poly(r)
    }
    if q == 2 then {
        return -math_internal_cos_poly(r)
    }
    return math_internal_sin_poly(r)
}

function math_tan(x: float) -> float {
    let s = math_sin(x)
    let c = math_cos(x)
    return s / c
}

function math_internal_atan_poly(x: float) -> float {
    // fdlibm atan kernel on |x| <= 7/16 (odd minimax polynomial).
    let z = x * x
    let w = z * z
    let a0 = 3.33333333333329318027e-01
    let a1 = -1.99999999998764832476e-01
    let a2 = 1.42857142725034663711e-01
    let a3 = -1.11111104054623557880e-01
    let a4 = 9.09088713343650656196e-02
    let a5 = -7.69187620504482999495e-02
    let a6 = 6.66107313738753120669e-02
    let a7 = -5.83357013379057348645e-02
    let a8 = 4.97687799461593236017e-02
    let a9 = -3.65315727442169155270e-02
    let a10 = 1.62858201153657823623e-02
    let s1 = z * (a0 + w * (a2 + w * (a4 + w * (a6 + w * (a8 + w * a10)))))
    let s2 = w * (a1 + w * (a3 + w * (a5 + w * (a7 + w * a9))))
    return x - x * (s1 + s2)
}

function math_internal_atan_small(u: float) -> float {
    // u >= 0 and u <= 1
    if u > 0.4375 then {
        let t = (u - 1.0) / (u + 1.0)
        return MATH_PI_4 + math_internal_atan_poly(t)
    }
    return math_internal_atan_poly(u)
}

function math_atan(x: float) -> float {
    if math_internal_is_nan(x) then {
        return MATH_NAN
    }
    if math_internal_is_infinite(x) then {
        if x < 0.0 then {
            return -MATH_PI_2
        }
        return MATH_PI_2
    }
    let negative = x < 0.0
    let mutable mut_x = x
    if negative then {
        mut_x = -mut_x
    }
    let mutable result = 0.0
    if mut_x > 1.0 then {
        result = MATH_PI_2 - math_internal_atan_small(1.0 / mut_x)
    } else {
        result = math_internal_atan_small(mut_x)
    }
    if negative then {
        return -result
    }
    return result
}

function math_asinh(x: float) -> float {
    if math_internal_is_nan(x) then {
        return MATH_NAN
    }
    if math_internal_is_infinite(x) then {
        return x
    }
    if x == 0.0 then {
        return x
    }
    let negative = x < 0.0
    let mutable mut_x = abs(x)
    let mutable result = 0.0
    if mut_x > 1.0e16 then {
        result = math_log(mut_x) + MATH_LN2
    } else {
        result = math_log(mut_x + sqrt(mut_x * mut_x + 1.0))
    }
    if negative then {
        return -result
    }
    return result
}

function math_acosh(x: float) -> float {
    if math_internal_is_nan(x) then {
        return MATH_NAN
    }
    if x < 1.0 then {
        return MATH_NAN
    }
    if x == 1.0 then {
        return 0.0
    }
    if math_internal_is_infinite(x) then {
        return MATH_INFINITY
    }
    return math_log(x + sqrt(x * x - 1.0))
}

function math_atanh(x: float) -> float {
    if math_internal_is_nan(x) then {
        return MATH_NAN
    }
    if x > 1.0 or x < -1.0 then {
        return MATH_NAN
    }
    if x == 1.0 then {
        return MATH_INFINITY
    }
    if x == -1.0 then {
        return MATH_NEG_INFINITY
    }
    return 0.5 * math_log((1.0 + x) / (1.0 - x))
}

function math_sinh(x: float) -> float {
    if math_internal_is_nan(x) then {
        return MATH_NAN
    }
    if math_internal_is_infinite(x) then {
        return x
    }
    if x == 0.0 then {
        return x
    }
    if abs(x) > 709.0 then {
        if x > 0.0 then {
            return MATH_INFINITY
        }
        return MATH_NEG_INFINITY
    }
    let ex = math_exp(x)
    if x > 0.0 then {
        return 0.5 * (ex - 1.0 / ex)
    }
    let emx = math_exp(-x)
    return -0.5 * (emx - 1.0 / emx)
}

function math_cosh(x: float) -> float {
    if math_internal_is_nan(x) then {
        return MATH_NAN
    }
    if math_internal_is_infinite(x) then {
        return MATH_INFINITY
    }
    if abs(x) > 710.0 then {
        return MATH_INFINITY
    }
    let ax = abs(x)
    let e = math_exp(ax)
    return 0.5 * (e + 1.0 / e)
}

function math_tanh(x: float) -> float {
    if math_internal_is_nan(x) then {
        return MATH_NAN
    }
    if math_internal_is_infinite(x) then {
        if x < 0.0 then {
            return -1.0
        }
        return 1.0
    }
    if x == 0.0 then {
        return x
    }
    let ax = abs(x)
    if ax > 20.0 then {
        if x > 0.0 then {
            return 1.0
        }
        return -1.0
    }
    let e2 = math_exp(2.0 * ax)
    let t = (e2 - 1.0) / (e2 + 1.0)
    if x < 0.0 then {
        return -t
    }
    return t
}

function math_cbrt(x: float) -> float {
    if math_internal_is_nan(x) then {
        return MATH_NAN
    }
    if math_internal_is_infinite(x) or x == 0.0 then {
        return x
    }
    let negative = x < 0.0
    let mutable mut_a = abs(x)
    let guess0 = math_ldexp(math_exp(math_log(mut_a) / 3.0), 0)
    let mutable mut_y = guess0
    let y1 = (2.0 * mut_y + mut_a / (mut_y * mut_y)) / 3.0
    let y2 = (2.0 * y1 + mut_a / (y1 * y1)) / 3.0
    let y3 = (2.0 * y2 + mut_a / (y2 * y2)) / 3.0
    let y4 = (2.0 * y3 + mut_a / (y3 * y3)) / 3.0
    if negative then {
        return -y4
    }
    return y4
}

function math_rsqrt(x: float) -> float {
    if x < 0.0 or math_internal_is_nan(x) then {
        return MATH_NAN
    }
    if x == 0.0 then {
        return MATH_INFINITY
    }
    if math_internal_is_infinite(x) then {
        return 0.0
    }
    return 1.0 / sqrt(x)
}

function math_internal_erfc_pos(ax: float) -> float {
    // Numerical Recipes erfc Chebyshev-like approximation, relative error ~1.2e-7.
    let t = 1.0 / (1.0 + 0.5 * ax)
    let poly = t * (1.00002368 + t * (0.37409196 + t * (0.09678418 + t * (-0.18628806 + t * (0.27886807 + t * (-1.13520398 + t * (1.48851587 + t * (-0.82215223 + t * 0.17087277))))))))
    return t * math_exp(-ax * ax - 1.26551223 + poly)
}

function math_erf(x: float) -> float {
    if math_internal_is_nan(x) then {
        return MATH_NAN
    }
    let ax = abs(x)
    if ax > 2.5 then {
        let tail = math_internal_erfc_pos(ax)
        let value = 1.0 - tail
        if x < 0.0 then {
            return -value
        }
        return value
    }
    let c = 1.1283791670955126
    let x2 = x * x
    let mutable term = x
    let mutable sum = x
    let mutable n = 1
    while n <= 120 {
        let ratio = -(x2) * ((2 * n - 1) as float) / (((2 * n + 1) * n) as float)
        term = term * ratio
        sum = sum + term
        if abs(term) < abs(sum) * 1.0e-17 then {
            break
        }
        n += 1
    }
    return c * sum
}

function math_erfc(x: float) -> float {
    if math_internal_is_nan(x) then {
        return MATH_NAN
    }
    let ax = abs(x)
    if ax > 2.5 then {
        let tail = math_internal_erfc_pos(ax)
        if x < 0.0 then {
            return 2.0 - tail
        }
        return tail
    }
    return 1.0 - math_erf(x)
}

function math_exp10(x: float) -> float {
    return math_exp(x * MATH_LN2 * MATH_LOG2_10)
}

function math_exp10m1(x: float) -> float {
    return math_expm1(x * MATH_LN2 * MATH_LOG2_10)
}

function math_exp2m1(x: float) -> float {
    return math_expm1(x * MATH_LN2)
}

function math_sinpi(x: float) -> float {
    if math_internal_is_nan(x) or math_internal_is_infinite(x) then {
        return MATH_NAN
    }
    if x == math_trunc(x) then {
        return 0.0
    }
    let r = x - 2.0 * math_round(x * 0.5)
    let neg = r < 0.0
    let mutable a = abs(r)
    if a > 0.5 then {
        a = 1.0 - a
    }
    let result = math_sin(a * MATH_PI)
    if neg then {
        return -result
    }
    return result
}

function math_cospi(x: float) -> float {
    if math_internal_is_nan(x) or math_internal_is_infinite(x) then {
        return MATH_NAN
    }
    let r = abs(x - 2.0 * math_round(x * 0.5))
    let mutable mut_a = r
    let mutable folded = false
    if r > 0.5 then {
        mut_a = 1.0 - r
        folded = true
    }
    let s = math_sin(mut_a * MATH_PI)
    let c = math_sqrt(1.0 - s * s)
    if folded then {
        return -c
    }
    return c
}

function math_tanpi(x: float) -> float {
    return math_sinpi(x) / math_cospi(x)
}

function math_asinpi(x: float) -> float {
    return math_asin(x) / MATH_PI
}

function math_acospi(x: float) -> float {
    return math_acos(x) / MATH_PI
}

function math_atanpi(x: float) -> float {
    return math_atan(x) / MATH_PI
}

function math_atan2pi(y: float, x: float) -> float {
    return math_atan2(y, x) / MATH_PI
}

function math_fmod(x: float, y: float) -> float {
    if math_internal_is_nan(x) or math_internal_is_nan(y) then {
        return MATH_NAN
    }
    if math_internal_is_infinite(x) or y == 0.0 then {
        return MATH_NAN
    }
    if math_internal_is_infinite(y) then {
        return x
    }
    if x == 0.0 then {
        return x
    }
    let negative = x < 0.0
    let mutable mut_a = abs(x)
    let mutable mut_b = abs(y)
    if mut_a < mut_b then {
        return x
    }
    // Exact binary reduction using frexp exact powers (avoid precision loss).
    let (_, ea) = math_frexp(mut_a)
    let (_, eb) = math_frexp(mut_b)
    let mutable steps = ea - eb
    let mutable b_shifted = math_ldexp(mut_b, steps)
    while steps > 0 {
        if mut_a >= b_shifted then {
            mut_a = mut_a - b_shifted
        }
        steps -= 1
        b_shifted = math_ldexp(b_shifted, -1)
    }
    if mut_a >= mut_b then {
        mut_a = mut_a - mut_b
    }
    if negative then {
        return -mut_a
    }
    return mut_a
}

function math_nextafter(x: float, y: float) -> float {
    if math_internal_is_nan(x) or math_internal_is_nan(y) then {
        return MATH_NAN
    }
    if x == y then {
        return y
    }
    if x == 0.0 then {
        if y > 0.0 then {
            return limits.FLOAT_TRUE_MIN
        }
        return -limits.FLOAT_TRUE_MIN
    }
    let negative = x < 0.0
    let away_zero = (y > 0.0) == (x > 0.0)
    let (m, e) = math_frexp(abs(x))
    let ulp = math_ldexp(1.0, e - 53)
    let mutable mut_a = abs(x)
    let mutable mut_next = 0.0
    if away_zero then {
        if mut_a >= limits.FLOAT_MAX then {
            if negative then {
                return math_inf(-1)
            }
            return math_inf(1)
        }
        mut_next = mut_a + ulp
        if mut_next == mut_a then {
            mut_next = mut_a + limits.FLOAT_TRUE_MIN
        }
    } else {
        mut_next = mut_a - ulp
        if mut_next == mut_a then {
            mut_next = mut_a - limits.FLOAT_TRUE_MIN
        }
        if mut_next < 0.0 then {
            mut_next = 0.0
        }
    }
    if negative then {
        return -mut_next
    }
    return mut_next
}

function math_nexttoward(x: float, y: float) -> float {
    return math_nextafter(x, y)
}

function math_next_up(x: float) -> float {
    return math_nextafter(x, math_inf(1))
}

function math_next_down(x: float) -> float {
    return math_nextafter(x, math_inf(-1))
}

function math_fdim(x: float, y: float) -> float {
    if math_internal_is_nan(x) or math_internal_is_nan(y) then {
        return MATH_NAN
    }
    if x > y then {
        return x - y
    }
    return 0.0
}

function math_powr(x: float, y: float) -> float {
    return math_pow(x, y)
}

function math_rootn(x: float, n: integer) -> float {
    if n == 0 then {
        return MATH_NAN
    }
    if x < 0.0 then {
        if (n % 2) == 0 then {
            return MATH_NAN
        }
        return -math_pow(-x, 1.0 / (n as float))
    }
    return math_pow(x, 1.0 / (n as float))
}

function math_pown(x: float, n: integer) -> float {
    return math_pow(x, n as float)
}

function math_compoundn(x: float, n: integer) -> float {
    return math_pow(1.0 + x, n as float)
}

function math_internal_two_prod(a: float, b: float) -> (float, float) {
    // Dekker/Veltkamp split, exact for moderate exponents (|a|,|b| < 2^995).
    let split = 134217729.0
    let ca = split * a
    let a_hi = ca - (ca - a)
    let a_lo = a - a_hi
    let cb = split * b
    let b_hi = cb - (cb - b)
    let b_lo = b - b_hi
    let p = a * b
    let err = ((a_hi * b_hi - p) + a_hi * b_lo + a_lo * b_hi) + a_lo * b_lo
    return (p, err)
}

function math_fma(x: float, y: float, z: float) -> float {
    if math_internal_is_nan(x) or math_internal_is_nan(y) or math_internal_is_nan(z) then {
        return MATH_NAN
    }
    if math_internal_is_infinite(x) or math_internal_is_infinite(y) then {
        if x == 0.0 or y == 0.0 then {
            return MATH_NAN
        }
        if math_internal_is_infinite(z) then {
            if (x > 0.0) != (y > 0.0) then {
                if z > 0.0 then {
                    return MATH_NAN
                }
                return MATH_NEG_INFINITY
            }
            if z < 0.0 then {
                return MATH_NAN
            }
            return MATH_INFINITY
        }
        return x * y
    }
    if math_internal_is_infinite(z) then {
        return z
    }
    if x == 0.0 or y == 0.0 then {
        return z
    }
    if z == 0.0 then {
        return x * y
    }
    // Exact product x*y = (p + err) * 2^k via mantissa decomposition.
    let (mx, ex) = math_frexp(x)
    let (my, ey) = math_frexp(y)
    let k = ex + ey
    let (p, err) = math_internal_two_prod(mx, my)
    let (mz, ez) = math_frexp(z)
    let d = ez - k
    let mutable z_scaled = 0.0
    if d >= -1074 and d <= 1023 then {
        z_scaled = math_ldexp(mz, d)
    } else if d > 1023 then {
        // z dominates massively; return z + product rounded via ldexp
        return math_ldexp(p, k) + z
    } else {
        // z negligible relative to product at this scale
        return math_ldexp(p + err, k)
    }
    // TwoSum p + z_scaled, then add err and round to binary64.
    let s = p + z_scaled
    let v = s - p
    let e = (p - (s - v)) + (z_scaled - v)
    let total_err = e + err
    return math_ldexp(s + total_err, k)
}

function math_sincos(x: float) -> (float, float) {
    return (math_sin(x), math_cos(x))
}

function math_total_order(x: float, y: float) -> integer {
    if math_internal_is_nan(x) and math_internal_is_nan(y) then {
        return 0
    }
    if math_internal_is_nan(x) then {
        return 1
    }
    if math_internal_is_nan(y) then {
        return -1
    }
    if x == y then {
        if x == 0.0 then {
            let sx = math_signbit(x)
            let sy = math_signbit(y)
            if sx != sy then {
                if sx then {
                    return -1
                }
                return 1
            }
            return 0
        }
        return 0
    }
    if x < y then {
        return -1
    }
    return 1
}

function math_total_order_magnitude(x: float, y: float) -> integer {
    return math_total_order(abs(x), abs(y))
}

function math_total_cmp(x: float, y: float) -> integer {
    return math_total_order(x, y)
}

function math_maximum(x: float, y: float) -> float {
    if math_internal_is_nan(x) or math_internal_is_nan(y) then {
        return MATH_NAN
    }
    if x > y then {
        return x
    }
    return y
}

function math_minimum(x: float, y: float) -> float {
    if math_internal_is_nan(x) or math_internal_is_nan(y) then {
        return MATH_NAN
    }
    if x < y then {
        return x
    }
    return y
}

function math_maximum_magnitude(x: float, y: float) -> float {
    return math_maximum(abs(x), abs(y))
}

function math_minimum_magnitude(x: float, y: float) -> float {
    return math_minimum(abs(x), abs(y))
}

function math_round_mode(x: float, mode: integer) -> float {
    if mode == 0 then {
        return math_roundeven(x)
    }
    if mode == 1 then {
        return math_floor(x)
    }
    if mode == 2 then {
        return math_ceil(x)
    }
    if mode == 3 then {
        return math_trunc(x)
    }
    if mode == 4 then {
        return math_round(x)
    }
    return x
}

function math_add(x: float, y: float) -> float {
    return x + y
}

function math_sub(x: float, y: float) -> float {
    return x - y
}

function math_mul(x: float, y: float) -> float {
    return x * y
}

function math_div(x: float, y: float) -> float {
    return x / y
}

function math_rem_euclid(x: float, y: float) -> float {
    let ay = abs(y)
    let r = math_fmod(x, ay)
    if r < 0.0 then {
        return r + ay
    }
    return r
}

function math_mul_add(x: float, y: float, z: float) -> float {
    return math_fma(x, y, z)
}


function math_remainder(x: float, y: float) -> float {
    let r = math_fmod(x, y)
    let half_y = abs(y) * 0.5
    if abs(r) > half_y then {
        let ax = abs(x)
        let ay = abs(y)
        let even_q = ((math_floor(ax / ay) as integer) % 2) == 0
        if r > 0.0 then {
            if even_q then {
                return r - ay
            }
            return r - ay
        }
        if even_q then {
            return r + ay
        }
        return r + ay
    }
    return r
}

function math_remquo(x: float, y: float) -> (float, integer) {
    let r = math_remainder(x, y)
    let q = math_round((x - r) / y)
    return (r, q as integer)
}

function math_tgamma(x: float) -> float {
    if math_internal_is_nan(x) then {
        return MATH_NAN
    }
    if math_internal_is_infinite(x) then {
        if x > 0.0 then {
            return MATH_INFINITY
        }
        return MATH_NAN
    }
    if x == 0.0 then {
        return MATH_INFINITY
    }
    if x == math_trunc(x) then {
        if x < 0.0 then {
            return MATH_NAN
        }
        let n = x as integer
        if n <= 0 then {
            return MATH_NAN
        }
        let mutable result = 1.0
        let mutable k = 2
        while k < n {
            result = result * (k as float)
            k += 1
        }
        return result
    }
    if x < 0.0 then {
        return MATH_PI / (math_sin(MATH_PI * x) * math_tgamma(1.0 - x))
    }
    let shifted = x + 6.0
    let mutable y = shifted
    // Lanczos approximation g=7, n=9 coefficients (double precision).
    let c0 = 0.99999999999980993
    let c1 = 676.5203681218851
    let c2 = -1259.1392167224028
    let c3 = 771.32342877765313
    let c4 = -176.61502916214059
    let c5 = 12.507343278686905
    let c6 = -0.13857109526572012
    let c7 = 9.9843695780195716e-6
    let c8 = 1.5056327351493116e-7
    let zm1 = shifted - 1.0
    let s = c0 + c1 / (zm1 + 1.0) + c2 / (zm1 + 2.0) + c3 / (zm1 + 3.0) + c4 / (zm1 + 4.0) + c5 / (zm1 + 5.0) + c6 / (zm1 + 6.0) + c7 / (zm1 + 7.0) + c8 / (zm1 + 8.0)
    let gamma_shifted = math_sqrt(2.0 * MATH_PI) * math_pow(zm1 + 7.5, zm1 + 0.5) * math_exp(0.0 - (zm1 + 7.5)) * s
    let mutable denom = 1.0
    let mutable k = 1
    while k <= 6 {
        denom = denom * (x + (k as float) - 1.0)
        k += 1
    }
    return gamma_shifted / denom
}

function math_lgamma(x: float) -> float {
    return math_log(abs(math_tgamma(x)))
}

function math_quantum_exponent(x: float) -> integer {
    if not math_internal_is_finite(x) or x == 0.0 then {
        return 0
    }
    let l = math_log10(abs(x))
    let fl = math_floor(l)
    let candidate = fl + 1.0
    if math_pow(10.0, candidate) <= abs(x) then {
        return candidate as integer
    }
    return fl as integer
}

function math_quantum(x: float) -> float {
    if not math_internal_is_finite(x) or x == 0.0 then {
        return x
    }
    return math_pow(10.0, math_quantum_exponent(x) as float)
}

function math_quantize(x: float, quantum: float) -> float {
    if not math_internal_is_finite(x) or not math_internal_is_finite(quantum) or quantum == 0.0 then {
        return x
    }
    let step = math_quantum(quantum)
    return math_roundeven(x / step) * step
}

function math_same_quantum(x: float, y: float) -> boolean {
    if not math_internal_is_finite(x) or not math_internal_is_finite(y) then {
        return true
    }
    if x == 0.0 or y == 0.0 then {
        return x == y
    }
    return math_quantum_exponent(x) == math_quantum_exponent(y)
}

function math_fpclassify(x: float) -> integer {
    if math_internal_is_nan(x) then {
        return 256
    }
    if math_internal_is_infinite(x) then {
        return 1280
    }
    if x == 0.0 then {
        return 16384
    }
    if abs(x) < limits.FLOAT_MIN then {
        return 17408
    }
    return 1024
}

function math_exec_asin(x: float) -> float {
    if math_internal_is_nan(x) then {
        return MATH_NAN
    }
    if x > 1.0 or x < -1.0 then {
        return MATH_NAN
    }
    if x == 1.0 then {
        return MATH_PI_2
    }
    if x == -1.0 then {
        return -MATH_PI_2
    }
    return math_atan(x / sqrt(1.0 - x * x))
}

function math_asin(x: float) -> float {
    return math_exec_asin(x)
}

function math_acos(x: float) -> float {
    if math_internal_is_nan(x) then {
        return MATH_NAN
    }
    if x > 1.0 or x < -1.0 then {
        return MATH_NAN
    }
    return MATH_PI_2 - math_exec_asin(x)
}

function math_atan2(y: float, x: float) -> float {
    if math_internal_is_nan(x) or math_internal_is_nan(y) then {
        return MATH_NAN
    }
    if x == 0.0 and y == 0.0 then {
        return 0.0
    }
    if math_internal_is_infinite(x) and math_internal_is_infinite(y) then {
        if x < 0.0 then {
            if y < 0.0 then {
                return -0.75 * MATH_PI
            }
            return 0.75 * MATH_PI
        }
        if y < 0.0 then {
            return -MATH_PI_4
        }
        return MATH_PI_4
    }
    if x == 0.0 then {
        if y > 0.0 then {
            return MATH_PI_2
        }
        if y < 0.0 then {
            return -MATH_PI_2
        }
    }
    if y == 0.0 then {
        if x > 0.0 then {
            return 0.0
        }
        return MATH_PI
    }
    let a = math_atan(y / x)
    if x > 0.0 then {
        return a
    }
    if y >= 0.0 then {
        return a + MATH_PI
    }
    return a - MATH_PI
}

function math_exec_hypot(x: float, y: float) -> float {
    if math_internal_is_infinite(x) or math_internal_is_infinite(y) then {
        return MATH_INFINITY
    }
    if math_internal_is_nan(x) or math_internal_is_nan(y) then {
        return MATH_NAN
    }
    let ax = abs(x)
    let ay = abs(y)
    if ax == 0.0 then {
        return ay
    }
    if ay == 0.0 then {
        return ax
    }
    let mutable ratio = 0.0
    if ax >= ay then {
        ratio = ay / ax
        return ax * sqrt(1.0 + ratio * ratio)
    }
    ratio = ax / ay
    return ay * sqrt(1.0 + ratio * ratio)
}

function math_hypot(x: float, y: float) -> float {
    return math_exec_hypot(x, y)
}

function math_internal_is_integer(y: float) -> boolean {
    if math_internal_is_nan(y) or math_internal_is_infinite(y) then {
        return false
    }
    return math_trunc(y) == y
}

function math_internal_is_odd_integer(y: float) -> boolean {
    if not math_internal_is_integer(y) then {
        return false
    }
    let yi = y as integer
    return (yi % 2) != 0
}

function math_exec_pow(x: float, y: float) -> float {
    if y == 0.0 then {
        return 1.0
    }
    if x == 1.0 then {
        return 1.0
    }
    if x == -1.0 then {
        if math_internal_is_integer(y) then {
            let whole = y as integer
            if (whole % 2) == 0 then {
                return 1.0
            }
            return -1.0
        }
        return MATH_NAN
    }
    if math_internal_is_nan(x) or math_internal_is_nan(y) then {
        return MATH_NAN
    }
    if x == 0.0 then {
        if y > 0.0 then {
            return 0.0
        }
        return MATH_INFINITY
    }
    if math_internal_is_infinite(y) then {
        let ax = abs(x)
        if y > 0.0 then {
            if ax > 1.0 then {
                return MATH_INFINITY
            }
            if ax < 1.0 then {
                return 0.0
            }
            return 1.0
        }
        if ax > 1.0 then {
            return 0.0
        }
        if ax < 1.0 then {
            return MATH_INFINITY
        }
        return 1.0
    }
    if x < 0.0 then {
        if not math_internal_is_integer(y) then {
            return MATH_NAN
        }
        if math_internal_is_odd_integer(y) then {
            return -math_exp(y * math_log(-x))
        }
        return math_exp(y * math_log(-x))
    }
    return math_exp(y * math_log(x))
}

function math_pow(x: float, y: float) -> float {
    return math_exec_pow(x, y)
}

function math_exp(x: float) -> float {
    if math_internal_is_nan(x) then {
        return MATH_NAN
    }
    if x > 709.782712893384 then {
        return MATH_INFINITY
    }
    if x < -745.1332191019427 then {
        return 0.0
    }
    let k = math_round(x * MATH_LOG2E)
    let ki = k as integer
    let r = x - k * MATH_LN2
    let mutable term = 1.0
    let mutable sum = 1.0
    let mutable n = 1
    while n <= 16 {
        term = term * r / (n as float)
        sum = sum + term
        n += 1
    }
    return math_ldexp(sum, ki)
}

function math_exp2(x: float) -> float {
    return math_exp(x * MATH_LN2)
}

function math_expm1(x: float) -> float {
    if math_internal_is_nan(x) then {
        return MATH_NAN
    }
    if abs(x) < 0.5 then {
        let mutable term = x
        let mutable sum = x
        let mutable n = 2
        while n <= 24 {
            term = term * x / (n as float)
            sum = sum + term
            n += 1
        }
        return sum
    }
    return math_exp(x) - 1.0
}

function math_log(x: float) -> float {
    if math_internal_is_nan(x) then {
        return MATH_NAN
    }
    if x < 0.0 then {
        return MATH_NAN
    }
    if x == 0.0 then {
        return MATH_NEG_INFINITY
    }
    if math_internal_is_infinite(x) then {
        return MATH_INFINITY
    }
    let (m0, e0) = math_frexp(x)
    let mutable m = m0
    let mutable e = e0
    if m < 0.7071067811865476 then {
        m = m * 2.0
        e -= 1
    }
    let z = (m - 1.0) / (m + 1.0)
    let z2 = z * z
    let mutable term = z
    let mutable sum = z
    let mutable n = 3
    while n <= 27 {
        term = term * z2
        sum = sum + term / (n as float)
        n += 2
    }
    let logm = 2.0 * sum
    return (e as float) * MATH_LN2 + logm
}

function math_log10(x: float) -> float {
    return math_log(x) * MATH_LOG10E
}

function math_log2(x: float) -> float {
    return math_log(x) * MATH_LOG2E
}

function math_log1p(x: float) -> float {
    if math_internal_is_nan(x) then {
        return MATH_NAN
    }
    if abs(x) < 0.5 then {
        let mutable n = 1
        let mutable term = x
        let mutable sum = 0.0
        let mutable sign = 1.0
        while n <= 40 {
            sum = sum + sign * term / (n as float)
            term = term * x
            sign = -sign
            n += 1
        }
        return sum
    }
    return math_log(1.0 + x)
}

function math_log10p1(x: float) -> float {
    return math_log1p(x) * MATH_LOG10E
}

function math_log2p1(x: float) -> float {
    return math_log1p(x) * MATH_LOG2E
}

function math_logp1(x: float) -> float {
    return math_log1p(x)
}

function math_logb(x: float) -> float {
    if math_internal_is_nan(x) then {
        return MATH_NAN
    }
    if math_internal_is_infinite(x) then {
        return MATH_INFINITY
    }
    if x == 0.0 then {
        return MATH_NEG_INFINITY
    }
    let (m, e) = math_frexp(abs(x))
    return ((e - 1) as float)
}

function math_ilogb(x: float) -> integer {
    if math_internal_is_nan(x) or x == 0.0 or math_internal_is_infinite(x) then {
        return limits.INTEGER_MIN
    }
    let (m, e) = math_frexp(abs(x))
    return e - 1
}

function math_llogb(x: float) -> integer {
    return math_ilogb(x)
}
















function math_nearbyint(x: float) -> float {
    return math_internal_roundeven_pure(x)
}

function math_rint(x: float) -> float {
    return math_internal_roundeven_pure(x)
}



function math_roundeven(x: float) -> float {
    return math_internal_roundeven_pure(x)
}

function math_canonicalize(x: float) -> float {
    // The X runtime already canonicalizes every NaN to one quiet NaN payload.
    if math_internal_is_nan(x) then {
        return MATH_NAN
    }
    return x
}

















function math_lrint(x: float) -> integer {
    return math_internal_roundeven_pure(x) as integer
}

function math_llrint(x: float) -> integer {
    return math_internal_roundeven_pure(x) as integer
}

function math_lround(x: float) -> integer {
    return math_round(x) as integer
}

function math_llround(x: float) -> integer {
    return math_round(x) as integer
}


function math_signbit(x: float) -> boolean {
    return math_internal_negative(x)
}

function math_nan() -> float {
    return MATH_NAN
}

function math_inf(sign: integer) -> float {
    if sign < 0 then {
        return MATH_NEG_INFINITY
    }
    return MATH_INFINITY
}

function math_copysign(x: float, y: float) -> float {
    let negative = 1.0 / y < 0.0
    let mutable magnitude = x
    if magnitude < 0.0 then {
        magnitude = -magnitude
    }
    if magnitude != magnitude then {
        magnitude = MATH_NAN
    }
    if negative then {
        return -magnitude
    }
    return magnitude
}









// Pure X binary scaling: x * 2^exponent with IEEE overflow/underflow
// behavior.  For very large exponents the multiplication is performed in
// bounded chunks so no host primitive is needed; large positive exponents
// overflow to +-inf, large negative exponents underflow to signed zero.
function math_ldexp(x: float, exponent: integer) -> float {
    if math_internal_is_nan(x) then {
        return x
    }
    if math_internal_is_infinite(x) then {
        return x
    }
    if x == 0.0 then {
        return x
    }
    let mutable result = x
    let mutable remaining = exponent
    while remaining > 0 {
        let mutable chunk = remaining
        if chunk > 1000 then {
            chunk = 1000
        }
        let factor = math_internal_pow2(chunk)
        result = result * factor
        remaining -= chunk
        if math_internal_is_infinite(result) then {
            return result
        }
    }
    while remaining < 0 {
        let mutable chunk = remaining
        if chunk < -1000 then {
            chunk = -1000
        }
        let factor = math_internal_pow2(chunk)
        result = result * factor
        remaining -= chunk
        if result == 0.0 then {
            return result
        }
    }
    return result
}

// 2^exponent for bounded non-positive/small exponents via exact float halving;
// for |exponent| > 1023 the result saturates to inf or 0.
function math_internal_pow2(exponent: integer) -> float {
    if exponent > 1023 then {
        return MATH_INFINITY
    }
    if exponent < -1074 then {
        return 0.0
    }
    let mutable result = 1.0
    let mutable steps = exponent
    let mutable step_value = 2.0
    if exponent < 0 then {
        steps = -exponent
        step_value = 0.5
    }
    let mutable i = 0
    while i < steps {
        result = result * step_value
        i += 1
    }
    return result
}

function math_scalbn(x: float, exponent: integer) -> float {
    return math_ldexp(x, exponent)
}

function math_scalbln(x: float, exponent: integer) -> float {
    return math_ldexp(x, exponent)
}





function math_frexp(x: float) -> (float, integer) {
    if math_internal_is_nan(x) or math_internal_is_infinite(x) then {
        return (x, -1)
    }
    if x == 0.0 then {
        return (x, 0)
    }
    let negative = x < 0.0
    let mutable magnitude = x
    if negative then {
        magnitude = -magnitude
    }
    let mutable exponent = 0
    while magnitude >= 1.0 {
        magnitude = magnitude / 2.0
        exponent += 1
    }
    while magnitude < 0.5 {
        magnitude = magnitude * 2.0
        exponent -= 1
    }
    if negative then {
        magnitude = -magnitude
    }
    return (magnitude, exponent)
}

function math_modf(x: float) -> (float, float) {
    if math_internal_is_nan(x) then {
        return (MATH_NAN, MATH_NAN)
    }
    if math_internal_is_infinite(x) then {
        if x < 0.0 then {
            return (-0.0, MATH_NEG_INFINITY)
        }
        return (0.0, MATH_INFINITY)
    }
    if x == 0.0 then {
        if 1.0 / x < 0.0 then {
            return (-0.0, -0.0)
        }
        return (0.0, 0.0)
    }
    let integral = math_trunc(x)
    let fraction = x - integral
    return (fraction, integral)
}



function math_is_normal(x: float) -> boolean {
    if x == 0.0 or math_internal_is_nan(x) or math_internal_is_infinite(x) then {
        return false
    }
    let magnitude = abs(x)
    return magnitude >= limits.FLOAT_MIN
}

function math_is_signaling(x: float) -> boolean {
    // X binary64 values canonicalize every NaN to a quiet NaN at creation
    // (runtime XV_CANONICAL_NAN), so a signaling NaN cannot be represented.
    return false
}





// C23 fmaximum_mag_num: like maximum_magnitude, but a NaN operand is ignored
// and the other operand is returned.
function math_maximum_magnitude_num(x: float, y: float) -> float {
    if x != x then {
        return y
    }
    if y != y then {
        return x
    }
    return math_maximum_magnitude(x, y)
}

// C23 fminimum_mag_num: like minimum_magnitude, but a NaN operand is ignored
// and the other operand is returned.
function math_minimum_magnitude_num(x: float, y: float) -> float {
    if x != x then {
        return y
    }
    if y != y then {
        return x
    }
    return math_minimum_magnitude(x, y)
}












function math_to_degrees(x: float) -> float {
    return x * 57.29577951308232
}

function math_to_radians(x: float) -> float {
    return x * 0.017453292519943295
}

function math_recip(x: float) -> float {
    return 1.0 / x
}

// Overflow-safe float midpoint: halves each operand before adding so finite
// operands near FLOAT_MAX do not overflow to infinity, and same-sign
// infinities remain infinite (opposite infinities still yield NaN).
function math_midpoint(a: float, b: float) -> float {
    if math_is_infinite(a) or math_is_infinite(b) then {
        return (a + b) / 2.0
    }
    if a == b then { return a }
    return a / 2.0 + b / 2.0
}

// Absolute difference that never overflows signed integer arithmetic: the
// result is returned in unsigned 64-bit bit-pattern form when the true
// difference exceeds INTEGER_MAX (matching unsigned abs_diff of i64::MIN and
// i64::MAX, which is 2^64 - 1).
function math_abs_diff(a: integer, b: integer) -> integer {
    if a >= b then {
        if b < 0 and a > limits.INTEGER_MAX + b then {
            return math_wrapping_sub(a, b)
        }
        return a - b
    }
    if a < 0 and b > limits.INTEGER_MAX + a then {
        return math_wrapping_sub(b, a)
    }
    return b - a
}

// Euclidean remainder in (-|y|, |y|] with the sign of y (Rust f64::rem_euclid
// and IEEE 754 remainder convention for positive operands).

// Euclidean division: x = div_euclid(x, y) * y + rem_euclid(x, y) with the
// Euclidean remainder always in [0, |y|) (Rust f64::div_euclid semantics).
function math_div_euclid(x: float, y: float) -> float {
    let quotient = math_trunc(x / y)
    let remainder = x - quotient * y
    if remainder < 0.0 then {
        if y > 0.0 then { return quotient - 1.0 }
        return quotient + 1.0
    }
    return quotient
}


function math_erfinv(x: float) -> float {
    if x <= -1.0 then { return math_inf(-1) }
    if x >= 1.0 then { return math_inf(1) }
    if x == 0.0 then { return 0.0 }
    // Newton refinement on erf starting from the binary-search bracket gives
    // near machine precision across the whole (-1, 1) domain.
    let target = abs(x)
    let mutable lo = 0.0
    let mutable hi = 1.0
    while math_erf(hi) < target {
        hi = hi * 2.0
    }
    let mutable k = 0
    while k < 96 {
        let mid = (lo + hi) / 2.0
        if math_erf(mid) < target then {
            lo = mid
        } else {
            hi = mid
        }
        k += 1
    }
    let mutable result = (lo + hi) / 2.0
    let derivative_scale = 1.1283791670955126
    let mutable iteration = 0
    while iteration < 3 {
        let residual = math_erf(result) - target
        let derivative = derivative_scale * math_exp(-result * result)
        if derivative > 0.0 then {
            let corrected = result - residual / derivative
            if corrected >= 0.0 and corrected <= hi * 2.0 then {
                result = corrected
            }
        }
        iteration += 1
    }
    let sign = math_sign(x) as float
    return sign * result
}

function math_erfcinv(x: float) -> float {
    if x < 0.0 or x > 2.0 then { return math_nan() }
    return math_erfinv(1.0 - x)
}

function math_bessel_j0(x: float) -> float {
    let ax = abs(x)
    if x == 0.0 then { return 1.0 }
    if ax > 8.0 then {
        let z = 8.0 / ax
        let y = z * z
        let p = 1.0 + y * (-0.001098628627 + y * (0.00002734510407 + y * (-0.000002073370639 + y * 0.0000002093887211)))
        let q = -0.01562499995 + y * (0.0001430488765 + y * (-0.000006911147651 + y * (0.0000007621095161 - y * 0.0000000934935152)))
        return math_sqrt(0.6366197723675814 / ax) * (math_cos(ax - 0.7853981633974483) * p - z * math_sin(ax - 0.7853981633974483) * q)
    }
    let y = x * x
    let p1 = 57568490574.0 + y * (-13362590354.0 + y * (651619640.7 + y * (-11214424.18 + y * (77392.33017 + y * (-184.9052456)))))
    let p2 = 57568490411.0 + y * (1029532985.0 + y * (9494680.718 + y * (59272.64853 + y * (267.8532712 + y))))
    return p1 / p2
}

function math_bessel_j1(x: float) -> float {
    if x == 0.0 then { return 0.0 }
    let ax = abs(x)
    if ax > 8.0 then {
        let z = 8.0 / ax
        let y = z * z
        let p = 1.0 + y * (0.00183105 + y * (-0.00003516396496 + y * (0.000002457520174 + y * -0.000000240337019)))
        let q = 0.04687499995 + y * (-0.0002002690873 + y * (0.000008449199096 + y * (-0.00000088228987 + y * 0.000000105787412)))
        let r = math_sqrt(0.6366197723675814 / ax) * (math_cos(ax - 2.356194490192345) * p - z * math_sin(ax - 2.356194490192345) * q)
        if x < 0.0 then { return -r }
        return r
    }
    let y = x * x
    let p1 = x * (72362614232.0 + y * (-7895059235.0 + y * (242396853.1 + y * (-2972611.439 + y * (15704.48260 + y * -30.16036606)))))
    let p2 = 144725228442.0 + y * (2300535178.0 + y * (18583304.74 + y * (99447.43394 + y * (376.9991397 + y))))
    return p1 / p2
}

function math_bessel_jn(n: integer, x: float) -> float {
    // Numerical Recipes (and C/Go math.Jn): negative integer order uses
    // J_{-n}(x) = (-1)^n J_n(x).
    if n < 0 then {
        let magnitude = -n
        let value = math_bessel_jn(magnitude, x)
        if magnitude % 2 == 1 then { return -value }
        return value
    }
    if n == 0 then { return math_bessel_j0(x) }
    if n == 1 then { return math_bessel_j1(x) }
    let ax = abs(x)
    if ax == 0.0 then { return 0.0 }
    let mutable jm = math_bessel_j0(x)
    let mutable j = math_bessel_j1(x)
    let mutable k = 1
    while k < n {
        let jp = ((2 * k) as float) / ax * j - jm
        jm = j
        j = jp
        k += 1
    }
    return j
}

function math_bessel_y0(x: float) -> float {
    if x <= 0.0 then { return math_nan() }
    if x > 8.0 then {
        let z = 8.0 / x
        let y = z * z
        let p = 1.0 + y * (-0.001098628627 + y * (0.00002734510407 + y * (-0.000002073370639 + y * 0.0000002093887211)))
        let q = -0.01562499995 + y * (0.0001430488765 + y * (-0.000006911147651 + y * (0.0000007621095161 - y * 0.0000000934935152)))
        return math_sqrt(0.6366197723675814 / x) * (math_sin(x - 0.7853981633974483) * p + z * math_cos(x - 0.7853981633974483) * q)
    }
    let y = x * x
    let r1 = -2957821389.0 + y * (7062834065.0 + y * (-512359803.6 + y * (10879881.29 + y * (-86327.92757 + y * 228.4622733))))
    let r2 = 40076544269.0 + y * (745249964.8 + y * (7189466.438 + y * (47447.26470 + y * (226.1030244 + y))))
    return r1 / r2 + 0.6366197723675814 * math_bessel_j0(x) * math_log(x)
}

function math_bessel_y1(x: float) -> float {
    if x <= 0.0 then { return math_nan() }
    if x > 8.0 then {
        let z = 8.0 / x
        let y = z * z
        let p = 1.0 + y * (0.00183105 + y * (-0.00003516396496 + y * (0.000002457520174 + y * -0.000000240337019)))
        let q = 0.04687499995 + y * (-0.0002002690873 + y * (0.000008449199096 + y * (-0.00000088228987 + y * 0.000000105787412)))
        return math_sqrt(0.6366197723675814 / x) * (math_sin(x - 2.356194490192345) * p + z * math_cos(x - 2.356194490192345) * q)
    }
    let y = x * x
    let r1 = x * (-0.4900604943e13 + y * (0.1275274390e13 + y * (-0.5153438139e11 + y * (0.7349264551e9 + y * (-0.4237922726e7 + y * 0.8511937935e4)))))
    let r2 = 0.2499580570e14 + y * (0.4244419664e12 + y * (0.3733650367e10 + y * (0.2245904002e8 + y * (0.1020426050e6 + y * (0.3549632885e3 + y)))))
    return r1 / r2 + 0.6366197723675814 * (math_bessel_j1(x) * math_log(x) - 1.0 / x)
}

function math_bessel_yn(n: integer, x: float) -> float {
    // Numerical Recipes: negative integer order uses Y_{-n}(x) = (-1)^n Y_n(x).
    if n < 0 then {
        let magnitude = -n
        let value = math_bessel_yn(magnitude, x)
        if magnitude % 2 == 1 then { return -value }
        return value
    }
    if n == 0 then { return math_bessel_y0(x) }
    if n == 1 then { return math_bessel_y1(x) }
    if x <= 0.0 then { return math_nan() }
    let ax = x
    let mutable ym = math_bessel_y0(x)
    let mutable y = math_bessel_y1(x)
    let mutable k = 1
    while k < n {
        let yp = ((2 * k) as float) / ax * y - ym
        ym = y
        y = yp
        k += 1
    }
    return y
}

function math_isqrt(x: integer) -> integer {
    if x < 0 then { _runtime_fail("math.isqrt: value must not be negative") }
    if x < 2 then { return x }
    let mutable low = 1
    let mutable high = x
    let mutable result = 0
    while low <= high {
        let mid = low + ((high - low) >> 1)
        if mid <= x / mid then {
            result = mid
            low = mid + 1
        } else {
            high = mid - 1
        }
    }
    return result
}

function math_ilog2(x: integer) -> integer {
    if x <= 0 then { _runtime_fail("math.ilog2: value must be positive") }
    return bits.bit_width(x) - 1
}

function math_ilog10(x: integer) -> integer {
    if x <= 0 then { _runtime_fail("math.ilog10: value must be positive") }
    let mutable value = x
    let mutable count = 0
    while value >= 10 {
        value = value / 10
        count += 1
    }
    return count
}

function math_checked_div(a: integer, b: integer) -> Option<integer> {
    if b == 0 then { return Option.none }
    if a == limits.INTEGER_MIN and b == -1 then { return Option.none }
    return Option.some(value: a / b)
}

function math_checked_rem(a: integer, b: integer) -> Option<integer> {
    if b == 0 then { return Option.none }
    if a == limits.INTEGER_MIN and b == -1 then { return Option.none }
    return Option.some(value: a % b)
}

function math_checked_pow(base: integer, exponent: integer) -> Option<integer> {
    if exponent < 0 then { return Option.none }
    // Exponentiation by squaring stays logarithmic in the exponent, so a
    // huge exponent with base 0, 1 or -1 completes immediately.
    let mutable result = 1
    let mutable factor = base
    let mutable remaining = exponent
    while remaining > 0 {
        if (remaining & 1) == 1 then {
            let step = math_checked_mul(result, factor)
            when step is {
                Option.some(value: v) => { result = v }
                Option.none => { return Option.none }
            }
        }
        remaining = remaining >> 1
        if remaining > 0 then {
            let square = math_checked_mul(factor, factor)
            when square is {
                Option.some(value: v) => { factor = v }
                Option.none => { return Option.none }
            }
        }
    }
    return Option.some(value: result)
}

function math_pow_integer(base: integer, exponent: integer) -> integer {
    let mutable result = 1
    let mutable i = 0
    while i < exponent {
        result = math_wrapping_mul(result, base)
        i += 1
    }
    return result
}

// Integer methods: checked, wrapping, saturating, overflowing, and sign parity.

function math_checked_abs(a: integer) -> Option<integer> {
    if a == limits.INTEGER_MIN then {
        return Option.none
    }
    if a < 0 then {
        return Option.some(value: -a)
    }
    return Option.some(value: a)
}

function math_wrapping_abs(a: integer) -> integer {
    if a < 0 then {
        return math_wrapping_negate(a)
    }
    return a
}

function math_saturating_abs(a: integer) -> integer {
    if a == limits.INTEGER_MIN then {
        return limits.INTEGER_MAX
    }
    if a < 0 then {
        return -a
    }
    return a
}

function math_overflowing_add(a: integer, b: integer) -> (integer, boolean) {
    let result = math_checked_add(a, b)
    when result is {
        Option.some(value: value) => { return (value, false) }
        Option.none => { return (math_wrapping_add(a, b), true) }
    }
}

function math_overflowing_sub(a: integer, b: integer) -> (integer, boolean) {
    let result = math_checked_sub(a, b)
    when result is {
        Option.some(value: value) => { return (value, false) }
        Option.none => { return (math_wrapping_sub(a, b), true) }
    }
}

function math_overflowing_mul(a: integer, b: integer) -> (integer, boolean) {
    let result = math_checked_mul(a, b)
    when result is {
        Option.some(value: value) => { return (value, false) }
        Option.none => { return (math_wrapping_mul(a, b), true) }
    }
}

function math_overflowing_negate(a: integer) -> (integer, boolean) {
    let result = math_checked_negate(a)
    when result is {
        Option.some(value: value) => { return (value, false) }
        Option.none => { return (math_wrapping_negate(a), true) }
    }
}

function math_overflowing_abs(a: integer) -> (integer, boolean) {
    if a < 0 then {
        let result = math_checked_abs(a)
        when result is {
            Option.some(value: value) => { return (value, false) }
            Option.none => { return (limits.INTEGER_MIN, true) }
        }
    }
    return (a, false)
}

function math_overflowing_div(a: integer, b: integer) -> (integer, boolean) {
    if b == 0 then {
        _runtime_fail("math.overflowing_div: divisor must not be zero")
    }
    let result = math_checked_div(a, b)
    when result is {
        Option.some(value: value) => { return (value, false) }
        Option.none => { return (limits.INTEGER_MIN, true) }
    }
}

function math_overflowing_rem(a: integer, b: integer) -> (integer, boolean) {
    if b == 0 then {
        _runtime_fail("math.overflowing_rem: divisor must not be zero")
    }
    if a == limits.INTEGER_MIN and b == -1 then {
        return (0, true)
    }
    return (a % b, false)
}

function math_overflowing_pow(base: integer, exponent: integer) -> (integer, boolean) {
    if exponent < 0 then {
        _runtime_fail("math.overflowing_pow: exponent must not be negative")
    }
    let mutable result = 1
    let mutable factor = base
    let mutable remaining = exponent
    let mutable overflow = false
    while remaining > 0 {
        if (remaining & 1) == 1 then {
            let product = math_checked_mul(result, factor)
            when product is {
                Option.some(value: value) => { result = value }
                Option.none => {
                    overflow = true
                    result = math_wrapping_mul(result, factor)
                }
            }
        }
        remaining = remaining >> 1
        if remaining > 0 then {
            let square = math_checked_mul(factor, factor)
            when square is {
                Option.some(value: value) => { factor = value }
                Option.none => {
                    overflow = true
                    factor = math_wrapping_mul(factor, factor)
                }
            }
        }
    }
    return (result, overflow)
}

function math_wrapping_div(a: integer, b: integer) -> integer {
    if b == 0 then {
        _runtime_fail("math.wrapping_div: divisor must not be zero")
    }
    if a == limits.INTEGER_MIN and b == -1 then {
        return limits.INTEGER_MIN
    }
    return a / b
}

function math_wrapping_rem(a: integer, b: integer) -> integer {
    if b == 0 then {
        _runtime_fail("math.wrapping_rem: divisor must not be zero")
    }
    return a % b
}

function math_wrapping_pow(base: integer, exponent: integer) -> integer {
    if exponent < 0 then {
        _runtime_fail("math.wrapping_pow: exponent must not be negative")
    }
    let mutable result = 1
    let mutable factor = base
    let mutable remaining = exponent
    while remaining > 0 {
        if (remaining & 1) == 1 then {
            result = math_wrapping_mul(result, factor)
        }
        remaining = remaining >> 1
        if remaining > 0 then {
            factor = math_wrapping_mul(factor, factor)
        }
    }
    return result
}

function math_wrapping_shl(value: integer, shift: integer) -> integer {
    let count = shift & 63
    return value << count
}

function math_wrapping_shr(value: integer, shift: integer) -> integer {
    let count = shift & 63
    return value >> count
}

function math_checked_shl(value: integer, shift: integer) -> Option<integer> {
    if shift < 0 or shift >= 64 then {
        return Option.none
    }
    return Option.some(value: value << shift)
}

function math_checked_shr(value: integer, shift: integer) -> Option<integer> {
    if shift < 0 or shift >= 64 then {
        return Option.none
    }
    return Option.some(value: value >> shift)
}

function math_saturating_div(a: integer, b: integer) -> integer {
    if b == 0 then {
        _runtime_fail("math.saturating_div: divisor must not be zero")
    }
    if a == limits.INTEGER_MIN and b == -1 then {
        return limits.INTEGER_MAX
    }
    return a / b
}

function math_saturating_pow(base: integer, exponent: integer) -> integer {
    if exponent < 0 then {
        _runtime_fail("math.saturating_pow: exponent must not be negative")
    }
    let mutable result = 1
    let mutable factor = base
    let mutable remaining = exponent
    while remaining > 0 {
        if (remaining & 1) == 1 then {
            result = math_saturating_mul(result, factor)
        }
        remaining = remaining >> 1
        if remaining > 0 then {
            factor = math_saturating_mul(factor, factor)
        }
    }
    return result
}

function math_signum(x: integer) -> integer {
    if x > 0 then {
        return 1
    }
    if x < 0 then {
        return -1
    }
    return 0
}

function math_is_positive(x: integer) -> boolean {
    return x > 0
}

function math_is_negative(x: integer) -> boolean {
    return x < 0
}

function math_is_even(x: integer) -> boolean {
    return (x % 2) == 0
}

function math_is_odd(x: integer) -> boolean {
    return (x % 2) != 0
}

// Number theory: Euclidean division, gcd/lcm, factorials, and combinatorics.

function math_euclid_rem(a: integer, b: integer) -> integer {
    if b == 0 then {
        _runtime_fail("math.euclid_rem: divisor must not be zero")
    }
    let remainder = a % b
    if remainder < 0 then {
        if b < 0 then {
            if b == limits.INTEGER_MIN then {
                return remainder - limits.INTEGER_MIN
            }
            return remainder - b
        }
        return remainder + b
    }
    return remainder
}

function math_euclid_div(a: integer, b: integer) -> integer {
    if b == 0 then {
        _runtime_fail("math.euclid_div: divisor must not be zero")
    }
    if b == -1 then {
        if a == limits.INTEGER_MIN then {
            _runtime_fail("math.euclid_div: result overflows integer")
        }
        return -a
    }
    let quotient = a / b
    let remainder = a % b
    if remainder < 0 then {
        if b > 0 then {
            return quotient - 1
        }
        return quotient + 1
    }
    return quotient
}

function math_gcd(a: integer, b: integer) -> integer {
    let mutable x = a
    let mutable y = b
    while y != 0 {
        let remainder = x % y
        x = y
        y = remainder
    }
    if x < 0 then {
        if x == limits.INTEGER_MIN then {
            _runtime_fail("math.gcd: result overflows integer")
        }
        return -x
    }
    return x
}

function math_checked_lcm(a: integer, b: integer) -> Option<integer> {
    if a == 0 or b == 0 then {
        return Option.some(value: 0)
    }
    if a == limits.INTEGER_MIN and b == limits.INTEGER_MIN then {
        return Option.none
    }
    let divisor = math_gcd(a, b)
    let reduced = a / divisor
    let product = math_checked_mul(reduced, b)
    when product is {
        Option.some(value: value) => {
            if value == limits.INTEGER_MIN then {
                return Option.none
            }
            if value < 0 then {
                return Option.some(value: -value)
            }
            return Option.some(value: value)
        }
        Option.none => { return Option.none }
    }
}

function math_lcm(a: integer, b: integer) -> integer {
    let result = math_checked_lcm(a, b)
    when result is {
        Option.some(value: value) => { return value }
        Option.none => { }
    }
    _runtime_fail("math.lcm: result overflows integer")
    return 0
}

function math_checked_factorial(n: integer) -> Option<integer> {
    if n < 0 then {
        return Option.none
    }
    let mutable result = 1
    let mutable i = 2
    while i <= n {
        let product = math_checked_mul(result, i)
        when product is {
            Option.some(value: value) => { result = value }
            Option.none => { return Option.none }
        }
        i += 1
    }
    return Option.some(value: result)
}

function math_factorial(n: integer) -> integer {
    if n < 0 then {
        _runtime_fail("math.factorial: value must not be negative")
    }
    let result = math_checked_factorial(n)
    when result is {
        Option.some(value: value) => { return value }
        Option.none => { }
    }
    _runtime_fail("math.factorial: result overflows integer")
    return 0
}

// Modular arithmetic (all moduli must be positive).

function math_add_mod(a: integer, b: integer, modulus: integer) -> integer {
    if modulus <= 0 then {
        _runtime_fail("math.add_mod: modulus must be positive")
    }
    let mutable x = a % modulus
    if x < 0 then {
        x += modulus
    }
    let mutable y = b % modulus
    if y < 0 then {
        y += modulus
    }
    if x >= modulus - y then {
        return x - (modulus - y)
    }
    return x + y
}

function math_mul_mod(a: integer, b: integer, modulus: integer) -> integer {
    if modulus <= 0 then {
        _runtime_fail("math.mul_mod: modulus must be positive")
    }
    let mutable x = a % modulus
    if x < 0 then {
        x += modulus
    }
    let mutable y = b % modulus
    if y < 0 then {
        y += modulus
    }
    let mutable result = 0
    while y > 0 {
        if (y & 1) == 1 then {
            result = math_add_mod(result, x, modulus)
        }
        y = y >> 1
        if y > 0 then {
            x = math_add_mod(x, x, modulus)
        }
    }
    return result
}

function math_pow_mod(base: integer, exponent: integer, modulus: integer) -> integer {
    if modulus <= 0 then {
        _runtime_fail("math.pow_mod: modulus must be positive")
    }
    if exponent < 0 then {
        _runtime_fail("math.pow_mod: exponent must not be negative")
    }
    if modulus == 1 then {
        return 0
    }
    let mutable factor = base % modulus
    if factor < 0 then {
        factor += modulus
    }
    let mutable result = 1
    let mutable remaining = exponent
    while remaining > 0 {
        if (remaining & 1) == 1 then {
            result = math_mul_mod(result, factor, modulus)
        }
        remaining = remaining >> 1
        if remaining > 0 then {
            factor = math_mul_mod(factor, factor, modulus)
        }
    }
    return result
}

// Deterministic Miller-Rabin primality test; the bases are exact for all
// signed 64-bit integers.
function math_is_prime(value: integer) -> boolean {
    let small = [2, 3, 5, 7, 11, 13, 17, 19, 23, 29, 31, 37]
    let mutable i = 0
    while i < small.length() {
        let prime = small[i]
        if value == prime then {
            return true
        }
        if value % prime == 0 then {
            return false
        }
        i += 1
    }
    if value < 2 then {
        return false
    }
    let mutable d = value - 1
    let mutable s = 0
    while (d & 1) == 0 {
        d = d >> 1
        s += 1
    }
    let bases = [2, 3, 5, 7, 11, 13, 17, 19, 23, 29, 31, 37]
    let mutable bindex = 0
    while bindex < bases.length() {
        let a = bases[bindex]
        let mutable x = math_pow_mod(a, d, value)
        if x != 1 and x != value - 1 then {
            let mutable r = 1
            let mutable witnessed = false
            while r < s and not witnessed {
                x = math_mul_mod(x, x, value)
                if x == value - 1 then {
                    witnessed = true
                }
                r += 1
            }
            if not witnessed then {
                return false
            }
        }
        bindex += 1
    }
    return true
}

function math_next_prime(value: integer) -> Option<integer> {
    if value < 2 then {
        return Option.some(value: 2)
    }
    let start = math_checked_add(value, 1)
    let mutable candidate = 0
    when start is {
        Option.some(value: next) => { candidate = next }
        Option.none => { return Option.none }
    }
    if candidate % 2 == 0 then {
        let bumped = math_checked_add(candidate, 1)
        when bumped is {
            Option.some(value: next) => { candidate = next }
            Option.none => { return Option.none }
        }
    }
    while candidate <= limits.INTEGER_MAX {
        if math_is_prime(candidate) then {
            return Option.some(value: candidate)
        }
        let stepped = math_checked_add(candidate, 2)
        when stepped is {
            Option.some(value: next) => { candidate = next }
            Option.none => { return Option.none }
        }
    }
    return Option.none
}

// Floating-point sign classification and small numerical helpers.

function math_is_sign_positive(x: float) -> boolean {
    return not math_internal_negative(x)
}

function math_is_sign_negative(x: float) -> boolean {
    return math_internal_negative(x)
}

function math_is_subnormal(x: float) -> boolean {
    let magnitude = abs(x)
    return magnitude != 0.0 and magnitude < limits.FLOAT_MIN
}


function math_round_ties_even(x: float) -> float {
    return math_internal_roundeven_pure(x)
}


function math_fract(x: float) -> float {
    return x - math_trunc(x)
}

function math_lerp(a: float, b: float, t: float) -> float {
    if t == 0.0 then {
        return a
    }
    if t == 1.0 then {
        return b
    }
    return a + (b - a) * t
}

function math_smoothstep(edge0: float, edge1: float, x: float) -> float {
    if edge0 == edge1 then {
        if x < edge0 then {
            return 0.0
        }
        return 1.0
    }
    let t = math_clamp((x - edge0) / (edge1 - edge0), 0.0, 1.0)
    return t * t * (3.0 - 2.0 * t)
}

function math_log_base(x: float, base: float) -> float {
    if base <= 0.0 or base == 1.0 then {
        return MATH_NAN
    }
    return math_log(x) / math_log(base)
}

function math_pow10(exponent: integer) -> float {
    return math_pow(10.0, exponent as float)
}

// IEEE-754 binary64 bit-pattern conversions.  Negative bit patterns use the
// signed 64-bit integer representation.

function math_to_bits(x: float) -> integer {
    if math_internal_is_nan(x) then {
        return 9221120237041090560
    }
    let negative = math_internal_negative(x)
    if x == 0.0 then {
        if negative then {
            return limits.INTEGER_MIN
        }
        return 0
    }
    if math_internal_is_infinite(x) then {
        let magnitude = 2047 << 52
        if negative then {
            return limits.INTEGER_MIN + magnitude
        }
        return magnitude
    }
    let (mantissa, exponent) = math_frexp(abs(x))
    let biased = exponent + 1022
    let mutable magnitude = 0
    if biased <= 0 then {
        let fraction = math_ldexp(mantissa, exponent + 1074) as integer
        magnitude = fraction
    } else {
        let fraction = (math_ldexp(mantissa, 53) as integer) - 4503599627370496
        magnitude = (biased << 52) | fraction
    }
    if negative then {
        return limits.INTEGER_MIN + magnitude
    }
    return magnitude
}

function math_from_bits(bits: integer) -> float {
    let negative = bits < 0
    let magnitude = bits & limits.INTEGER_MAX
    let exponent = (magnitude >> 52) & 2047
    let fraction = magnitude & 4503599627370495
    if exponent == 2047 then {
        if fraction != 0 then {
            return MATH_NAN
        }
        if negative then {
            return MATH_NEG_INFINITY
        }
        return MATH_INFINITY
    }
    if exponent == 0 then {
        if fraction == 0 then {
            if negative then {
                return -0.0
            }
            return 0.0
        }
        let value = math_ldexp(fraction as float, -1074)
        if negative then {
            return -value
        }
        return value
    }
    let mantissa = 1.0 + (fraction as float) / 4503599627370496.0
    let value = math_ldexp(mantissa, exponent - 1023)
    if negative then {
        return -value
    }
    return value
}

// Integer division rounded toward negative infinity.
function math_div_floor(a: integer, b: integer) -> integer {
    if b == 0 then {
        _runtime_fail("math.div_floor: divisor must not be zero")
    }
    if b == -1 then {
        if a == limits.INTEGER_MIN then {
            _runtime_fail("math.div_floor: result overflows integer")
        }
        return -a
    }
    let quotient = a / b
    let remainder = a % b
    if remainder != 0 and ((remainder < 0) != (b < 0)) then {
        return quotient - 1
    }
    return quotient
}

// Integer division rounded toward positive infinity.
function math_div_ceil(a: integer, b: integer) -> integer {
    if b == 0 then {
        _runtime_fail("math.div_ceil: divisor must not be zero")
    }
    if b == -1 then {
        if a == limits.INTEGER_MIN then {
            _runtime_fail("math.div_ceil: result overflows integer")
        }
        return -a
    }
    let quotient = a / b
    let remainder = a % b
    if remainder != 0 and ((remainder < 0) == (b < 0)) then {
        return quotient + 1
    }
    return quotient
}

// Integer division truncated toward zero.
function math_div_trunc(a: integer, b: integer) -> integer {
    if b == 0 then {
        _runtime_fail("math.div_trunc: divisor must not be zero")
    }
    return a / b
}

// Remainder with the sign of the divisor (floor modulus).
function math_mod_floor(a: integer, b: integer) -> integer {
    if b == 0 then {
        _runtime_fail("math.mod_floor: divisor must not be zero")
    }
    let remainder = a % b
    if remainder != 0 and ((remainder < 0) != (b < 0)) then {
        return remainder + b
    }
    return remainder
}

// Reports whether |a - b| <= tolerance.
function math_approx_equal_abs(a: float, b: float, tolerance: float) -> boolean {
    if tolerance < 0.0 then {
        return false
    }
    return abs(a - b) <= tolerance
}

// Reports whether |a - b| <= tolerance * max(|a|, |b|).
function math_approx_equal_rel(a: float, b: float, tolerance: float) -> boolean {
    if tolerance < 0.0 then {
        return false
    }
    if a == b then {
        return true
    }
    let scale = math_max(abs(a), abs(b))
    return abs(a - b) <= tolerance * scale
}

// Integer logarithm: largest e such that base^e <= value (value > 0, base >= 2).
function math_ilog(value: integer, base: integer) -> integer {
    if value <= 0 then {
        _runtime_fail("math.ilog: value must be positive")
    }
    if base < 2 then {
        _runtime_fail("math.ilog: base must be at least 2")
    }
    let mutable current = value
    let mutable result = 0
    while current >= base {
        current = current / base
        result += 1
    }
    return result
}

function math_checked_ilog(value: integer, base: integer) -> Option<integer> {
    if value <= 0 or base < 2 then {
        return Option.none
    }
    return Option.some(value: math_ilog(value, base))
}

function math_checked_ilog2(value: integer) -> Option<integer> {
    if value <= 0 then {
        return Option.none
    }
    return Option.some(value: math_ilog2(value))
}

function math_checked_ilog10(value: integer) -> Option<integer> {
    if value <= 0 then {
        return Option.none
    }
    return Option.some(value: math_ilog10(value))
}

// Checked Euclidean division: none on zero divisor or overflow.
function math_checked_euclid_div(a: integer, b: integer) -> Option<integer> {
    if b == 0 then {
        return Option.none
    }
    if a == limits.INTEGER_MIN and b == -1 then {
        return Option.none
    }
    return Option.some(value: math_euclid_div(a, b))
}

function math_checked_euclid_rem(a: integer, b: integer) -> Option<integer> {
    if b == 0 then {
        return Option.none
    }
    if a == limits.INTEGER_MIN and b == -1 then {
        return Option.none
    }
    return Option.some(value: math_euclid_rem(a, b))
}

// Nextafter32 returns the next representable float32 value after x towards y.
// Pure X binary32/binary64 bit-pattern conversions (round-to-nearest-even for
// float64 -> float32, matching C (float) casts and IEEE 754).
function math_internal_round_shift_right(m: integer, shift: integer) -> integer {
    // Rounds non-negative integer m divided by 2^shift, ties to even.
    if shift <= 0 then {
        return m << (-shift)
    }
    if shift >= 64 then {
        if shift == 64 then {
            if m > 0 then { return 0 }
        }
        return 0
    }
    let q = m >> shift
    let mask = (1 << shift) - 1
    let rem = m & mask
    let half = 1 << (shift - 1)
    if rem > half then {
        return q + 1
    }
    if rem == half then {
        if (q % 2) != 0 then {
            return q + 1
        }
    }
    return q
}

function math_f32_bits_from_float(x: float) -> integer {
    if math_internal_is_nan(x) then {
        return 2143289344
    }
    let negative = math_internal_negative(x)
    let mutable sign = 0
    if negative then {
        sign = 2147483648
    }
    if x == 0.0 then {
        return sign
    }
    if math_internal_is_infinite(x) then {
        return sign | 2139095040
    }
    let mutable mut_a = abs(x)
    let (m, e) = math_frexp(mut_a)
    // x = m * 2^e, m in [0.5, 1); exact 53-bit integer significand.
    let m53 = math_ldexp(m, 53) as integer
    let mutable mut_e = e - 1
    if mut_e > 127 then {
        return sign | 2139095040
    }
    if mut_e < -126 then {
        // Subnormal f32: value = m53 * 2^(mut_e - 52 + 149) = m53 * 2^(mut_e + 97)
        let shift = -(mut_e + 97)
        let mutable sig = m53
        if shift > 0 then {
            sig = math_internal_round_shift_right(m53, shift)
        }
        if sig == 0 then {
            return sign
        }
        if sig >= 8388608 then {
            // rounded up to smallest normal
            return sign | 8388608
        }
        return sign | sig
    }
    let top = math_internal_round_shift_right(m53, 29)
    let mutable mut_sig = top
    let mutable mut_exp = mut_e
    let mutable exponent_field = mut_exp + 127
    if mut_sig >= 16777216 then {
        mut_sig = mut_sig >> 1
        exponent_field += 1
        if exponent_field >= 255 then {
            return sign | 2139095040
        }
    }
    let frac = mut_sig - 8388608
    return sign | (exponent_field << 23) | frac
}

function math_f32_from_bits(bits: integer) -> float {
    let magnitude = bits & 4294967295
    let negative = (magnitude & 2147483648) != 0
    let exponent = (magnitude >> 23) & 255
    let fraction = magnitude & 8388607
    if exponent == 255 then {
        if fraction != 0 then {
            return MATH_NAN
        }
        if negative then {
            return MATH_NEG_INFINITY
        }
        return MATH_INFINITY
    }
    if exponent == 0 then {
        if fraction == 0 then {
            if negative then {
                return -0.0
            }
            return 0.0
        }
        let value = math_ldexp(fraction as float, -149)
        if negative then {
            return -value
        }
        return value
    }
    let value = math_ldexp(1.0 + (fraction as float) / 8388608.0, exponent - 127)
    if negative then {
        return -value
    }
    return value
}

function math_f64_bits_from_float(x: float) -> integer {
    return math_to_bits(x)
}

function math_f64_from_bits(bits: integer) -> float {
    return math_from_bits(bits)
}

function math_nextafter32(x: float, y: float) -> float {
    if x != x or y != y then {
        return x + y
    }
    let xb = math_f32_bits_from_float(x) & 4294967295
    let yb = math_f32_bits_from_float(y) & 4294967295
    if xb == yb then {
        return math_f32_from_bits(xb)
    }
    if xb == 0 or xb == 2147483648 then {
        return math_f32_from_bits((yb & 2147483648) | 1)
    }
    let xneg = xb >= 2147483648
    let yneg = yb >= 2147483648
    let mutable next_bits = xb
    if x == y then {
        next_bits = xb
    } else if y > x then {
        if xneg then {
            next_bits = xb - 1
        } else {
            next_bits = xb + 1
        }
    } else {
        if xneg then {
            next_bits = xb + 1
        } else {
            next_bits = xb - 1
        }
    }
    if next_bits > 4294967295 then {
        next_bits = 4294967295
    }
    if xneg and next_bits < 0 then {
        next_bits = 4294967295
    }
    return math_f32_from_bits(next_bits)
}

