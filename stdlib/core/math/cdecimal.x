// X standard library: C23 decimal floating-point arithmetic (module cdecimal)
//
// Implements the C23 <decimalfp.h> / <stdlib.h> decimal types decimal32,
// decimal64 and decimal128 as a CDecimal record:
//   * `coefficient` is an arbitrary-precision non-negative BigInt,
//   * `exponent` is a base-10 exponent (value = (-1)^negative * coefficient *
//     10^exponent),
//   * `precision` (7, 16 or 34 digits), `emax` and `emin` record the format,
//   * `special` holds finite (0), infinity (1), quiet NaN (2) or signaling
//     NaN (3).
//
// Arithmetic (add, sub, mul, div, fma, sqrt, quantize) uses exact BigInt
// integer arithmetic and rounds to the destination format with IEEE 754
// round-half-even (or explicit rounding modes) including subnormal clamping
// and overflow/underflow classification.

module cdecimal

import bigint
import errors
import format
import math
import parse
import strings

constant CDECIMAL_FINITE = 0
constant CDECIMAL_INFINITE = 1
constant CDECIMAL_QNAN = 2
constant CDECIMAL_SNAN = 3

constant CDECIMAL_ROUND_HALF_EVEN = 0
constant CDECIMAL_ROUND_HALF_UP = 1
constant CDECIMAL_ROUND_DOWN = 2
constant CDECIMAL_ROUND_UP = 3
constant CDECIMAL_ROUND_CEILING = 4
constant CDECIMAL_ROUND_FLOOR = 5

constant CDECIMAL_PRECISION_32 = 7
constant CDECIMAL_PRECISION_64 = 16
constant CDECIMAL_PRECISION_128 = 34
constant CDECIMAL_EMAX_32 = 96
constant CDECIMAL_EMIN_32 = -95
constant CDECIMAL_EMAX_64 = 384
constant CDECIMAL_EMIN_64 = -383
constant CDECIMAL_EMAX_128 = 6144
constant CDECIMAL_EMIN_128 = -6143

record CDecimal {
    negative: boolean,
    coefficient: BigInt,
    exponent: integer,
    precision: integer,
    emax: integer,
    emin: integer,
    special: integer,
}

// ---- constructors and predicates -------------------------------------------

function cdecimal_make(negative: boolean, coefficient: BigInt, exponent: integer, precision: integer, emax: integer, emin: integer, special: integer) -> CDecimal {
    return CDecimal(
        negative: negative,
        coefficient: coefficient,
        exponent: exponent,
        precision: precision,
        emax: emax,
        emin: emin,
        special: special)
}

function cdecimal_emax_for(precision: integer) -> integer {
    if precision == 7 then { return CDECIMAL_EMAX_32 }
    if precision == 16 then { return CDECIMAL_EMAX_64 }
    return CDECIMAL_EMAX_128
}

function cdecimal_emin_for(precision: integer) -> integer {
    if precision == 7 then { return CDECIMAL_EMIN_32 }
    if precision == 16 then { return CDECIMAL_EMIN_64 }
    return CDECIMAL_EMIN_128
}

function cdecimal_zero_precision(precision: integer, negative: boolean) -> CDecimal {
    return cdecimal_make(negative, bigint.from_integer(0), 0, precision, cdecimal_emax_for(precision), cdecimal_emin_for(precision), CDECIMAL_FINITE)
}

function cdecimal_nan_precision(precision: integer, negative: boolean) -> CDecimal {
    return cdecimal_make(negative, bigint.from_integer(0), 0, precision, cdecimal_emax_for(precision), cdecimal_emin_for(precision), CDECIMAL_QNAN)
}

function cdecimal_infinity_precision(precision: integer, negative: boolean) -> CDecimal {
    return cdecimal_make(negative, bigint.from_integer(0), 0, precision, cdecimal_emax_for(precision), cdecimal_emin_for(precision), CDECIMAL_INFINITE)
}

function cdecimal_is_nan(value: CDecimal) -> boolean {
    return value.special == CDECIMAL_QNAN or value.special == CDECIMAL_SNAN
}

function cdecimal_is_signaling_nan(value: CDecimal) -> boolean {
    return value.special == CDECIMAL_SNAN
}

function cdecimal_is_infinite(value: CDecimal) -> boolean {
    return value.special == CDECIMAL_INFINITE
}

function cdecimal_is_finite(value: CDecimal) -> boolean {
    return value.special == CDECIMAL_FINITE
}

function cdecimal_is_zero(value: CDecimal) -> boolean {
    return value.special == CDECIMAL_FINITE and bigint.is_zero(value.coefficient)
}

function cdecimal_signbit(value: CDecimal) -> boolean {
    return value.negative
}

function cdecimal_negate(value: CDecimal) -> CDecimal {
    return CDecimal(
        negative: not value.negative,
        coefficient: value.coefficient,
        exponent: value.exponent,
        precision: value.precision,
        emax: value.emax,
        emin: value.emin,
        special: value.special)
}

// ---- bigint helpers --------------------------------------------------------

function cdecimal_pow10(count: integer) -> BigInt {
    if count < 0 then {
        errors.panic("cdecimal: negative power of ten")
    }
    return bigint.pow(bigint.from_integer(10), count)
}

function cdecimal_digits(value: BigInt) -> integer {
    let magnitude = bigint.abs(value)
    if bigint.is_zero(magnitude) then {
        return 1
    }
    return bigint.to_string(magnitude).length()
}

// ---- rounding --------------------------------------------------------------

// Rounds a finite decimal (negative, coefficient >= 0, exponent, format
// bounds) to the format precision and exponent range using the given rounding
// mode.  `sticky` signals that additional non-zero digits lie below the
// coefficient (used by division and square root).
function cdecimal_round_unsigned(negative: boolean, coefficient: BigInt, exponent: integer, precision: integer, emax: integer, emin: integer, mode: integer, sticky: boolean) -> CDecimal {
    let mutable coef = coefficient
    let mutable exp = exponent
    let etiny = emin - (precision - 1)
    if bigint.is_zero(coef) then {
        let mutable zero_exp = exp
        if zero_exp > emax then {
            zero_exp = emax
        }
        if zero_exp < etiny then {
            zero_exp = etiny
        }
        return cdecimal_make(negative, bigint.from_integer(0), zero_exp, precision, emax, emin, CDECIMAL_FINITE)
    }
    let mut_do_round = true
    // Determine how many decimal digits to drop.
    let digits_now = cdecimal_digits(coef)
    let mutable drop = 0
    if digits_now > precision then {
        drop = digits_now - precision
    }
    if exp + drop < etiny then {
        drop += etiny - (exp + drop)
    }
    if drop > 0 then {
        let divisor = cdecimal_pow10(drop)
        let division = bigint.divmod(coef, divisor)
        let quotient = division.quotient
        let remainder = division.remainder
        let mutable mut_q = quotient
        let double_rem = bigint.mul(remainder, bigint.from_integer(2))
        let cmp = bigint.compare(double_rem, divisor)
        let remainder_nonzero = not bigint.is_zero(remainder)
        let mutable mut_increment = false
        if mode == CDECIMAL_ROUND_DOWN then {
            mut_increment = false
        } else if mode == CDECIMAL_ROUND_UP then {
            // Round away from zero: increment whenever any discarded digit is
            // non-zero (including a sticky tail below the coefficient).
            mut_increment = remainder_nonzero or sticky
        } else if mode == CDECIMAL_ROUND_CEILING then {
            mut_increment = (remainder_nonzero or sticky) and not negative
        } else if mode == CDECIMAL_ROUND_FLOOR then {
            mut_increment = (remainder_nonzero or sticky) and negative
        } else if mode == CDECIMAL_ROUND_HALF_UP then {
            // Round to nearest, ties away from zero: increment when the
            // discarded part is at least half (2*remainder >= divisor), with a
            // sticky tail counting as strictly above half.
            if cmp > 0 or (cmp == 0 and (remainder_nonzero or sticky)) then {
                mut_increment = true
            }
        } else {
            // half-even (default)
            if cmp > 0 then {
                mut_increment = true
            } else if cmp == 0 and (sticky or bigint.is_odd(mut_q)) then {
                mut_increment = true
            }
        }
        if mut_increment then {
            mut_q = bigint.add(mut_q, bigint.from_integer(1))
        }
        exp += drop
        if cdecimal_digits(mut_q) > precision then {
            let extra = bigint.divmod(mut_q, bigint.from_integer(10))
            mut_q = extra.quotient
            exp += 1
        }
        coef = mut_q
    }
    if bigint.is_zero(coef) then {
        let mutable zero_exp = exp
        if zero_exp > emax then {
            zero_exp = emax
        }
        if zero_exp < etiny then {
            zero_exp = etiny
        }
        return cdecimal_make(negative, coef, zero_exp, precision, emax, emin, CDECIMAL_FINITE)
    }
    let adjusted = exp + cdecimal_digits(coef) - 1
    if adjusted > emax then {
        return cdecimal_make(negative, bigint.from_integer(0), emax, precision, emax, emin, CDECIMAL_INFINITE)
    }
    return cdecimal_make(negative, coef, exp, precision, emax, emin, CDECIMAL_FINITE)
}

// Converts a decimal operand to a different destination format (precision,
// emax, emin), rounding with round-half-even.
function cdecimal_convert(value: CDecimal, precision: integer, emax: integer, emin: integer) -> CDecimal {
    if value.special == CDECIMAL_INFINITE then {
        return cdecimal_make(value.negative, bigint.from_integer(0), 0, precision, emax, emin, CDECIMAL_INFINITE)
    }
    if value.special == CDECIMAL_QNAN or value.special == CDECIMAL_SNAN then {
        return cdecimal_make(value.negative, bigint.from_integer(0), 0, precision, emax, emin, value.special)
    }
    return cdecimal_round_unsigned(value.negative, value.coefficient, value.exponent, precision, emax, emin, CDECIMAL_ROUND_HALF_EVEN, false)
}

// ---- parsing ---------------------------------------------------------------

function cdecimal_parse_format(text: string, precision: integer, emax: integer, emin: integer) -> Result<CDecimal, Error> {
    let cleaned = strings.trim(text)
    let n = cleaned.length()
    if n == 0 then {
        return Result.error(problem: errors.new(kind: ErrorKind.invalid_input, message: "cdecimal.parse: empty input"))
    }
    let mutable pos = 0
    let mutable negative = false
    if cleaned[pos] == '+' then {
        pos += 1
    } else if cleaned[pos] == '-' then {
        negative = true
        pos += 1
    }
    if pos >= n then {
        return Result.error(problem: errors.new(kind: ErrorKind.invalid_input, message: "cdecimal.parse: missing digits"))
    }
    let remainder = cleaned[from pos until n]
    let lower = strings.to_ascii_lower(remainder)
    if lower == "nan" then {
        return Result.ok(value: cdecimal_make(negative, bigint.from_integer(0), 0, precision, emax, emin, CDECIMAL_QNAN))
    }
    if lower == "snan" then {
        return Result.ok(value: cdecimal_make(negative, bigint.from_integer(0), 0, precision, emax, emin, CDECIMAL_SNAN))
    }
    if lower == "inf" or lower == "infinity" then {
        return Result.ok(value: cdecimal_make(negative, bigint.from_integer(0), 0, precision, emax, emin, CDECIMAL_INFINITE))
    }
    // Collect digits and exponent.
    let mutable digits_text = ""
    let mutable seen_digit = false
    let mutable seen_point = false
    let mutable fraction_digits = 0
    let mutable exponent_text = ""
    let mutable exponent_negative = false
    let mutable exponent_seen = false
    let mutable exponent_signed = false
    let mutable exponent_digits = 0
    while pos < n {
        let ch = cleaned[pos]
        let code = ch as integer
        if code >= 48 and code <= 57 then {
            if exponent_seen then {
                exponent_text = exponent_text + string(ch)
                exponent_digits += 1
            } else {
                digits_text = digits_text + string(ch)
                seen_digit = true
                if seen_point then {
                    fraction_digits += 1
                }
            }
        } else if ch == '.' and not exponent_seen and not seen_point then {
            seen_point = true
        } else if (ch == 'e' or ch == 'E') and not exponent_seen and seen_digit then {
            exponent_seen = true
        } else if (ch == '+' or ch == '-') and exponent_seen and exponent_digits == 0 and not exponent_signed then {
            exponent_signed = true
            if ch == '-' then {
                exponent_negative = true
            }
        } else {
            return Result.error(problem: errors.new(kind: ErrorKind.invalid_input, message: "cdecimal.parse: invalid character in number"))
        }
        pos += 1
    }
    if not seen_digit then {
        return Result.error(problem: errors.new(kind: ErrorKind.invalid_input, message: "cdecimal.parse: missing digits"))
    }
    if exponent_seen and exponent_digits == 0 then {
        return Result.error(problem: errors.new(kind: ErrorKind.invalid_input, message: "cdecimal.parse: missing exponent digits"))
    }
    let mutable explicit_exponent = 0
    if exponent_seen then {
        when parse.integer(exponent_text, 10) is {
            Result.ok(value: e) => {
                explicit_exponent = e
                if exponent_negative then {
                    explicit_exponent = -explicit_exponent
                }
            }
            Result.error(problem: e) => {
                return Result.error(problem: errors.new(kind: ErrorKind.out_of_range, message: "cdecimal.parse: exponent is out of range"))
            }
        }
    }
    let mutable coef = bigint.parse(digits_text)
    let exponent = explicit_exponent - fraction_digits
    return Result.ok(value: cdecimal_round_unsigned(negative, coef, exponent, precision, emax, emin, CDECIMAL_ROUND_HALF_EVEN, false))
}

function cdecimal_parse(text: string) -> Result<CDecimal, Error> {
    return cdecimal_parse_format(text, CDECIMAL_PRECISION_64, CDECIMAL_EMAX_64, CDECIMAL_EMIN_64)
}

function cdecimal_parse32(text: string) -> Result<CDecimal, Error> {
    return cdecimal_parse_format(text, CDECIMAL_PRECISION_32, CDECIMAL_EMAX_32, CDECIMAL_EMIN_32)
}

function cdecimal_parse64(text: string) -> Result<CDecimal, Error> {
    return cdecimal_parse_format(text, CDECIMAL_PRECISION_64, CDECIMAL_EMAX_64, CDECIMAL_EMIN_64)
}

function cdecimal_parse128(text: string) -> Result<CDecimal, Error> {
    return cdecimal_parse_format(text, CDECIMAL_PRECISION_128, CDECIMAL_EMAX_128, CDECIMAL_EMIN_128)
}

// C23 strtodN / strtodNx / strtod32 / strtod64 / strtod128 entry points.
function cdecimal_strtod(text: string) -> Result<CDecimal, Error> {
    return cdecimal_parse64(text)
}

function cdecimal_strtod32(text: string) -> Result<CDecimal, Error> {
    return cdecimal_parse32(text)
}

function cdecimal_strtod64(text: string) -> Result<CDecimal, Error> {
    return cdecimal_parse64(text)
}

function cdecimal_strtod128(text: string) -> Result<CDecimal, Error> {
    return cdecimal_parse128(text)
}

function cdecimal_strtodx(text: string) -> Result<CDecimal, Error> {
    return cdecimal_parse128(text)
}

function cdecimal_wcstod32(text: string) -> Result<CDecimal, Error> {
    return cdecimal_parse32(text)
}

function cdecimal_wcstod64(text: string) -> Result<CDecimal, Error> {
    return cdecimal_parse64(text)
}

function cdecimal_wcstod128(text: string) -> Result<CDecimal, Error> {
    return cdecimal_parse128(text)
}

// ---- formatting ------------------------------------------------------------

function cdecimal_to_fixed(value: CDecimal) -> string {
    if value.special == CDECIMAL_QNAN or value.special == CDECIMAL_SNAN then {
        return "NaN"
    }
    if value.special == CDECIMAL_INFINITE then {
        if value.negative then { return "-Infinity" }
        return "Infinity"
    }
    let digits = bigint.to_string(bigint.abs(value.coefficient))
    let mutable body = ""
    if value.exponent >= 0 then {
        let mutable zeros = ""
        let mutable i = 0
        while i < value.exponent {
            zeros = zeros + "0"
            i += 1
        }
        body = digits + zeros
        if value.negative then {
            body = "-" + body
        }
        return body
    }
    let point = digits.length() + value.exponent
    if point > 0 then {
        body = digits[from 0 until point] + "." + digits[from point until digits.length()]
    } else {
        let mutable zeros = ""
        let mutable i = 0
        while i < -point {
            zeros = zeros + "0"
            i += 1
        }
        body = "0." + zeros + digits
    }
    if value.negative then {
        body = "-" + body
    }
    return body
}

function cdecimal_to_scientific(value: CDecimal) -> string {
    if value.special == CDECIMAL_QNAN or value.special == CDECIMAL_SNAN then {
        return "NaN"
    }
    if value.special == CDECIMAL_INFINITE then {
        if value.negative then { return "-Infinity" }
        return "Infinity"
    }
    if bigint.is_zero(value.coefficient) then {
        let exponent = value.exponent
        let mutable sign = "+"
        let mutable mag = exponent
        if mag < 0 then {
            sign = "-"
            mag = -mag
        }
        let exp_text = format.padded_integer(mag, 2, "0")
        let mutable body = "0e" + sign + exp_text
        if value.negative then {
            body = "-" + body
        }
        return body
    }
    let digits = bigint.to_string(bigint.abs(value.coefficient))
    let exponent = value.exponent + digits.length() - 1
    let mut_mantissa = ""
    let mutable mantissa = digits[from 0 until 1]
    if digits.length() > 1 then {
        mantissa = mantissa + "." + digits[from 1 until digits.length()]
    }
    let mutable sign = "+"
    let mutable mag = exponent
    if mag < 0 then {
        sign = "-"
        mag = -mag
    }
    let exp_text = format.padded_integer(mag, 2, "0")
    let mutable body = mantissa + "e" + sign + exp_text
    if value.negative then {
        body = "-" + body
    }
    return body
}

function cdecimal_to_string(value: CDecimal) -> string {
    if value.special != CDECIMAL_FINITE then {
        return cdecimal_to_scientific(value)
    }
    let digits = cdecimal_digits(value.coefficient)
    let adjusted = value.exponent + digits - 1
    if adjusted < -6 or adjusted > 20 then {
        return cdecimal_to_scientific(value)
    }
    return cdecimal_to_fixed(value)
}

// ---- arithmetic ------------------------------------------------------------

// Adds two finite decimals exactly (no rounding to precision); used by add and
// by fma after an exact product.
function cdecimal_add_exact(a: CDecimal, b: CDecimal, precision: integer, emax: integer, emin: integer) -> CDecimal {
    let mutable negative = false
    let mutable mut_coef = bigint.from_integer(0)
    let mutable mut_exp = 0
    let mutable base_exp = b.exponent
    if a.exponent < b.exponent then {
        base_exp = a.exponent
    }
    let shift_a = a.exponent - base_exp
    let shift_b = b.exponent - base_exp
    let mutable scaled_a = a.coefficient
    if shift_a > 0 then {
        scaled_a = bigint.mul(a.coefficient, cdecimal_pow10(shift_a))
    }
    let mutable scaled_b = b.coefficient
    if shift_b > 0 then {
        scaled_b = bigint.mul(b.coefficient, cdecimal_pow10(shift_b))
    }
    let sign_a = a.negative
    let sign_b = b.negative
    let mutable mut_sum = bigint.from_integer(0)
    let mutable mut_negative = false
    if sign_a == sign_b then {
        mut_sum = bigint.add(scaled_a, scaled_b)
        mut_negative = sign_a
        if bigint.is_zero(mut_sum) and sign_a then {
            mut_negative = true
        }
    } else {
        let cmp = bigint.compare(scaled_a, scaled_b)
        if cmp >= 0 then {
            mut_sum = bigint.sub(scaled_a, scaled_b)
            mut_negative = sign_a
        } else {
            mut_sum = bigint.sub(scaled_b, scaled_a)
            mut_negative = sign_b
        }
        if bigint.is_zero(mut_sum) then {
            mut_negative = false
        }
    }
    mut_coef = mut_sum
    mut_exp = base_exp
    if bigint.is_zero(mut_coef) then {
        return cdecimal_make(mut_negative, mut_coef, mut_exp, precision, emax, emin, CDECIMAL_FINITE)
    }
    return cdecimal_make(mut_negative, mut_coef, mut_exp, precision, emax, emin, CDECIMAL_FINITE)
}

function cdecimal_add(a: CDecimal, b: CDecimal) -> CDecimal {
    let precision = a.precision
    let emax = a.emax
    let emin = a.emin
    if cdecimal_is_nan(a) or cdecimal_is_nan(b) then {
        return cdecimal_nan_precision(precision, false)
    }
    if cdecimal_is_infinite(a) or cdecimal_is_infinite(b) then {
        if cdecimal_is_infinite(a) and cdecimal_is_infinite(b) and a.negative != b.negative then {
            return cdecimal_nan_precision(precision, false)
        }
        if cdecimal_is_infinite(a) then {
            return cdecimal_convert(a, precision, emax, emin)
        }
        return cdecimal_convert(b, precision, emax, emin)
    }
    let converted_a = cdecimal_round_unsigned(a.negative, a.coefficient, a.exponent, precision, emax, emin, CDECIMAL_ROUND_HALF_EVEN, false)
    let converted_b = cdecimal_round_unsigned(b.negative, b.coefficient, b.exponent, precision, emax, emin, CDECIMAL_ROUND_HALF_EVEN, false)
    let exact = cdecimal_add_exact(converted_a, converted_b, precision, emax, emin)
    return cdecimal_round_unsigned(exact.negative, exact.coefficient, exact.exponent, precision, emax, emin, CDECIMAL_ROUND_HALF_EVEN, false)
}

function cdecimal_sub(a: CDecimal, b: CDecimal) -> CDecimal {
    return cdecimal_add(a, cdecimal_negate(b))
}

function cdecimal_mul(a: CDecimal, b: CDecimal) -> CDecimal {
    let precision = a.precision
    let emax = a.emax
    let emin = a.emin
    if cdecimal_is_nan(a) or cdecimal_is_nan(b) then {
        return cdecimal_nan_precision(precision, false)
    }
    let negative = a.negative != b.negative
    if cdecimal_is_infinite(a) or cdecimal_is_infinite(b) then {
        let other_zero = (cdecimal_is_infinite(a) and cdecimal_is_zero(b)) or (cdecimal_is_infinite(b) and cdecimal_is_zero(a))
        if other_zero then {
            return cdecimal_nan_precision(precision, false)
        }
        return cdecimal_infinity_precision(precision, negative)
    }
    let ca = cdecimal_round_unsigned(a.negative, a.coefficient, a.exponent, precision, emax, emin, CDECIMAL_ROUND_HALF_EVEN, false)
    let cb = cdecimal_round_unsigned(b.negative, b.coefficient, b.exponent, precision, emax, emin, CDECIMAL_ROUND_HALF_EVEN, false)
    let product = bigint.mul(ca.coefficient, cb.coefficient)
    let exponent = ca.exponent + cb.exponent
    return cdecimal_round_unsigned(negative, product, exponent, precision, emax, emin, CDECIMAL_ROUND_HALF_EVEN, false)
}

function cdecimal_div(a: CDecimal, b: CDecimal) -> CDecimal {
    let precision = a.precision
    let emax = a.emax
    let emin = a.emin
    if cdecimal_is_nan(a) or cdecimal_is_nan(b) then {
        return cdecimal_nan_precision(precision, false)
    }
    let negative = a.negative != b.negative
    if cdecimal_is_infinite(a) then {
        if cdecimal_is_infinite(b) then {
            return cdecimal_nan_precision(precision, false)
        }
        return cdecimal_infinity_precision(precision, negative)
    }
    if cdecimal_is_infinite(b) then {
        return cdecimal_zero_precision(precision, negative)
    }
    let ca = cdecimal_round_unsigned(a.negative, a.coefficient, a.exponent, precision, emax, emin, CDECIMAL_ROUND_HALF_EVEN, false)
    let cb = cdecimal_round_unsigned(b.negative, b.coefficient, b.exponent, precision, emax, emin, CDECIMAL_ROUND_HALF_EVEN, false)
    if bigint.is_zero(cb.coefficient) then {
        if bigint.is_zero(ca.coefficient) then {
            return cdecimal_nan_precision(precision, false)
        }
        return cdecimal_infinity_precision(precision, negative)
    }
    if bigint.is_zero(ca.coefficient) then {
        return cdecimal_zero_precision(precision, negative)
    }
    let da = cdecimal_digits(ca.coefficient)
    let db = cdecimal_digits(cb.coefficient)
    let mutable scale = precision + 2 - (da - db)
    if scale < 0 then {
        scale = 0
    }
    let mutable mut_numerator = ca.coefficient
    if scale > 0 then {
        mut_numerator = bigint.mul(ca.coefficient, cdecimal_pow10(scale))
    }
    let numerator = mut_numerator
    let division = bigint.divmod(numerator, cb.coefficient)
    let mutable quotient = division.quotient
    let remainder = division.remainder
    let sticky = not bigint.is_zero(remainder)
    let preferred_exp = ca.exponent - cb.exponent
    let mutable exponent = ca.exponent - cb.exponent - scale
    if not sticky then {
        // Exact quotient: reduce trailing zeros towards the IEEE preferred
        // exponent (ea - eb) while keeping the rescaling exact.
        while exponent < preferred_exp {
            let reduced = bigint.divmod(quotient, bigint.from_integer(10))
            if not bigint.is_zero(reduced.remainder) then {
                break
            }
            quotient = reduced.quotient
            exponent += 1
        }
    }
    return cdecimal_round_unsigned(negative, quotient, exponent, precision, emax, emin, CDECIMAL_ROUND_HALF_EVEN, sticky)
}

// Fused multiply-add: a * b + c with a single rounding.
function cdecimal_fma(a: CDecimal, b: CDecimal, c: CDecimal) -> CDecimal {
    let precision = a.precision
    let emax = a.emax
    let emin = a.emin
    if cdecimal_is_nan(a) or cdecimal_is_nan(b) or cdecimal_is_nan(c) then {
        return cdecimal_nan_precision(precision, false)
    }
    let product_negative = a.negative != b.negative
    if cdecimal_is_infinite(a) or cdecimal_is_infinite(b) then {
        let other_zero = (cdecimal_is_infinite(a) and cdecimal_is_zero(b)) or (cdecimal_is_infinite(b) and cdecimal_is_zero(a))
        if other_zero then {
            return cdecimal_nan_precision(precision, false)
        }
        if cdecimal_is_infinite(c) and c.negative != product_negative then {
            return cdecimal_nan_precision(precision, false)
        }
        return cdecimal_infinity_precision(precision, product_negative)
    }
    if cdecimal_is_infinite(c) then {
        return cdecimal_convert(c, precision, emax, emin)
    }
    let ca = cdecimal_round_unsigned(a.negative, a.coefficient, a.exponent, precision, emax, emin, CDECIMAL_ROUND_HALF_EVEN, false)
    let cb = cdecimal_round_unsigned(b.negative, b.coefficient, b.exponent, precision, emax, emin, CDECIMAL_ROUND_HALF_EVEN, false)
    let cc = cdecimal_round_unsigned(c.negative, c.coefficient, c.exponent, precision, emax, emin, CDECIMAL_ROUND_HALF_EVEN, false)
    let product = bigint.mul(ca.coefficient, cb.coefficient)
    let product_exp = ca.exponent + cb.exponent
    let prod = cdecimal_make(product_negative, product, product_exp, precision, emax, emin, CDECIMAL_FINITE)
    let exact = cdecimal_add_exact(prod, cc, precision, emax, emin)
    return cdecimal_round_unsigned(exact.negative, exact.coefficient, exact.exponent, precision, emax, emin, CDECIMAL_ROUND_HALF_EVEN, false)
}

function cdecimal_sqrt(a: CDecimal) -> CDecimal {
    let precision = a.precision
    let emax = a.emax
    let emin = a.emin
    if cdecimal_is_nan(a) then {
        return cdecimal_nan_precision(precision, false)
    }
    if cdecimal_is_infinite(a) then {
        if a.negative then {
            return cdecimal_nan_precision(precision, false)
        }
        return cdecimal_infinity_precision(precision, false)
    }
    let ca = cdecimal_round_unsigned(a.negative, a.coefficient, a.exponent, precision, emax, emin, CDECIMAL_ROUND_HALF_EVEN, false)
    if bigint.is_zero(ca.coefficient) then {
        return cdecimal_zero_precision(precision, ca.negative)
    }
    if ca.negative then {
        return cdecimal_nan_precision(precision, false)
    }
    let mutable mut_coef = ca.coefficient
    let mutable mut_exp = ca.exponent
    if mut_exp % 2 != 0 then {
        mut_coef = bigint.mul(mut_coef, bigint.from_integer(10))
        mut_exp = mut_exp - 1
    }
    let digits = cdecimal_digits(mut_coef)
    let want = 2 * (precision + 3)
    let mutable extra = 0
    if digits < want then {
        extra = (want - digits + 1) / 2
    }
    let scaled = bigint.mul(mut_coef, cdecimal_pow10(2 * extra))
    let mutable root = bigint.sqrt(scaled)
    let squared = bigint.mul(root, root)
    let sticky = bigint.compare(squared, scaled) != 0
    let preferred_exp = mut_exp / 2
    let mutable result_exp = (mut_exp - 2 * extra) / 2
    if not sticky then {
        // Exact root: trim trailing zeros down to the preferred exponent
        // floor(e/2) so sqrt(9) is 3 rather than 3.000000000000000.
        while result_exp < preferred_exp {
            let reduced = bigint.divmod(root, bigint.from_integer(10))
            if not bigint.is_zero(reduced.remainder) then {
                break
            }
            root = reduced.quotient
            result_exp += 1
        }
    }
    return cdecimal_round_unsigned(false, root, result_exp, precision, emax, emin, CDECIMAL_ROUND_HALF_EVEN, sticky)
}

// quantize: rounds value so its exponent equals target_exponent (half-even).
function cdecimal_quantize(value: CDecimal, target_exponent: integer) -> Result<CDecimal, Error> {
    if cdecimal_is_nan(value) then {
        return Result.ok(value: cdecimal_nan_precision(value.precision, value.negative))
    }
    if cdecimal_is_infinite(value) then {
        return Result.ok(value: value)
    }
    let precision = value.precision
    let emax = value.emax
    let emin = value.emin
    if target_exponent > emax or target_exponent < emin - (precision - 1) then {
        return Result.error(problem: errors.new(kind: ErrorKind.out_of_range, message: "cdecimal.quantize: target exponent is outside the format range"))
    }
    let shift = target_exponent - value.exponent
    if shift > 0 then {
        // target exponent is larger: drop `shift` digits with half-even rounding
        let division = bigint.divmod(value.coefficient, cdecimal_pow10(shift))
        let quotient = division.quotient
        let remainder = division.remainder
        let mutable rounded = quotient
        let double_rem = bigint.mul(remainder, bigint.from_integer(2))
        let cmp = bigint.compare(double_rem, cdecimal_pow10(shift))
        if cmp > 0 or (cmp == 0 and bigint.is_odd(quotient)) then {
            rounded = bigint.add(rounded, bigint.from_integer(1))
        }
        if cdecimal_digits(rounded) > precision then {
            return Result.error(problem: errors.new(kind: ErrorKind.out_of_range, message: "cdecimal.quantize: result exceeds precision"))
        }
        return Result.ok(value: cdecimal_make(value.negative, rounded, target_exponent, precision, emax, emin, CDECIMAL_FINITE))
    }
    let scaled = bigint.mul(value.coefficient, cdecimal_pow10(-shift))
    if cdecimal_digits(scaled) > precision then {
        return Result.error(problem: errors.new(kind: ErrorKind.out_of_range, message: "cdecimal.quantize: result exceeds precision"))
    }
    return Result.ok(value: cdecimal_make(value.negative, scaled, target_exponent, precision, emax, emin, CDECIMAL_FINITE))
}

// compare: -1, 0, 1 for ordered operands; 2 signals unordered (NaN).
function cdecimal_compare(a: CDecimal, b: CDecimal) -> integer {
    if cdecimal_is_nan(a) or cdecimal_is_nan(b) then {
        return 2
    }
    if cdecimal_is_infinite(a) or cdecimal_is_infinite(b) then {
        if cdecimal_is_infinite(a) and cdecimal_is_infinite(b) then {
            if a.negative == b.negative then { return 0 }
            if a.negative then { return -1 }
            return 1
        }
        if cdecimal_is_infinite(a) then {
            if a.negative then { return -1 }
            return 1
        }
        if b.negative then { return 1 }
        return -1
    }
    // compare signed finite values by aligning exponents
    let ca = a.coefficient
    let cb = b.coefficient
    if bigint.is_zero(ca) and bigint.is_zero(cb) then {
        return 0
    }
    let mut_negative_a = a.negative and not bigint.is_zero(ca)
    let mut_negative_b = b.negative and not bigint.is_zero(cb)
    if mut_negative_a != mut_negative_b then {
        if mut_negative_a then { return -1 }
        return 1
    }
    let mutable base_exp = b.exponent
    if a.exponent < b.exponent then {
        base_exp = a.exponent
    }
    let sa = a.exponent - base_exp
    let sb = b.exponent - base_exp
    let mutable mut_va = ca
    if sa > 0 then {
        mut_va = bigint.mul(ca, cdecimal_pow10(sa))
    }
    let mutable mut_vb = cb
    if sb > 0 then {
        mut_vb = bigint.mul(cb, cdecimal_pow10(sb))
    }
    let va = mut_va
    let vb = mut_vb
    let order = bigint.compare(va, vb)
    if mut_negative_a then {
        return -order
    }
    return order
}

// ---- tgmath decimal32 / decimal64 wrappers ---------------------------------

function cdecimal_d32_add(a: CDecimal, b: CDecimal) -> CDecimal {
    return cdecimal_add(cdecimal_convert(a, 7, CDECIMAL_EMAX_32, CDECIMAL_EMIN_32), cdecimal_convert(b, 7, CDECIMAL_EMAX_32, CDECIMAL_EMIN_32))
}

function cdecimal_d32_sub(a: CDecimal, b: CDecimal) -> CDecimal {
    return cdecimal_sub(cdecimal_convert(a, 7, CDECIMAL_EMAX_32, CDECIMAL_EMIN_32), cdecimal_convert(b, 7, CDECIMAL_EMAX_32, CDECIMAL_EMIN_32))
}

function cdecimal_d32_mul(a: CDecimal, b: CDecimal) -> CDecimal {
    return cdecimal_mul(cdecimal_convert(a, 7, CDECIMAL_EMAX_32, CDECIMAL_EMIN_32), cdecimal_convert(b, 7, CDECIMAL_EMAX_32, CDECIMAL_EMIN_32))
}

function cdecimal_d32_div(a: CDecimal, b: CDecimal) -> CDecimal {
    return cdecimal_div(cdecimal_convert(a, 7, CDECIMAL_EMAX_32, CDECIMAL_EMIN_32), cdecimal_convert(b, 7, CDECIMAL_EMAX_32, CDECIMAL_EMIN_32))
}

function cdecimal_d32_fma(a: CDecimal, b: CDecimal, c: CDecimal) -> CDecimal {
    return cdecimal_fma(
        cdecimal_convert(a, 7, CDECIMAL_EMAX_32, CDECIMAL_EMIN_32),
        cdecimal_convert(b, 7, CDECIMAL_EMAX_32, CDECIMAL_EMIN_32),
        cdecimal_convert(c, 7, CDECIMAL_EMAX_32, CDECIMAL_EMIN_32))
}

function cdecimal_d32_sqrt(a: CDecimal) -> CDecimal {
    return cdecimal_sqrt(cdecimal_convert(a, 7, CDECIMAL_EMAX_32, CDECIMAL_EMIN_32))
}

function cdecimal_d64_add(a: CDecimal, b: CDecimal) -> CDecimal {
    return cdecimal_add(cdecimal_convert(a, 16, CDECIMAL_EMAX_64, CDECIMAL_EMIN_64), cdecimal_convert(b, 16, CDECIMAL_EMAX_64, CDECIMAL_EMIN_64))
}

function cdecimal_d64_sub(a: CDecimal, b: CDecimal) -> CDecimal {
    return cdecimal_sub(cdecimal_convert(a, 16, CDECIMAL_EMAX_64, CDECIMAL_EMIN_64), cdecimal_convert(b, 16, CDECIMAL_EMAX_64, CDECIMAL_EMIN_64))
}

function cdecimal_d64_mul(a: CDecimal, b: CDecimal) -> CDecimal {
    return cdecimal_mul(cdecimal_convert(a, 16, CDECIMAL_EMAX_64, CDECIMAL_EMIN_64), cdecimal_convert(b, 16, CDECIMAL_EMAX_64, CDECIMAL_EMIN_64))
}

function cdecimal_d64_div(a: CDecimal, b: CDecimal) -> CDecimal {
    return cdecimal_div(cdecimal_convert(a, 16, CDECIMAL_EMAX_64, CDECIMAL_EMIN_64), cdecimal_convert(b, 16, CDECIMAL_EMAX_64, CDECIMAL_EMIN_64))
}

function cdecimal_d64_fma(a: CDecimal, b: CDecimal, c: CDecimal) -> CDecimal {
    return cdecimal_fma(
        cdecimal_convert(a, 16, CDECIMAL_EMAX_64, CDECIMAL_EMIN_64),
        cdecimal_convert(b, 16, CDECIMAL_EMAX_64, CDECIMAL_EMIN_64),
        cdecimal_convert(c, 16, CDECIMAL_EMAX_64, CDECIMAL_EMIN_64))
}

function cdecimal_d64_sqrt(a: CDecimal) -> CDecimal {
    return cdecimal_sqrt(cdecimal_convert(a, 16, CDECIMAL_EMAX_64, CDECIMAL_EMIN_64))
}

// ---- strfromd formatting ---------------------------------------------------

function cdecimal_hex_nibbles(value: integer, count: integer) -> string {
    let alphabet = "0123456789abcdef"
    let mutable out = ""
    let mutable i = count - 1
    while i >= 0 {
        let digit = (value >> (i * 4)) & 15
        out = out + string(alphabet[digit])
        i -= 1
    }
    return out
}

function cdecimal_hex_trim_zeros(text: string) -> string {
    let mutable end = text.length()
    while end > 0 and text[end - 1] == '0' {
        end -= 1
    }
    return text[from 0 until end]
}

// Formats a binary64 value in C23 printf %a/%A hexadecimal notation,
// including sign, precision rounding, width and padding flags.
function cdecimal_strfromd_hex(value: float, conversion: character, flags: string, width: integer, precision: integer, has_precision: boolean) -> string {
    let uppercase = conversion == 'A'
    let negative = math.signbit(value)
    let mutable sign = ""
    if negative then {
        sign = "-"
    } else if strings.contains(flags, "+") then {
        sign = "+"
    } else if strings.contains(flags, " ") then {
        sign = " "
    }
    let is_nan = math.is_nan(value)
    let is_inf = math.is_infinite(value)
    let mutable body = ""
    if is_nan then {
        body = "nan"
    } else if is_inf then {
        body = "inf"
    } else {
        let bits = math.to_bits(math.abs(value))
        let exponent_field = (bits >> 52) & 2047
        let fraction = bits & 4503599627370495
        let mutable lead = 1
        let mutable exponent = 0
        if exponent_field == 0 then {
            lead = 0
            if fraction == 0 then {
                exponent = 0
            } else {
                exponent = -1022
            }
        } else {
            exponent = exponent_field - 1023
        }
        let mutable frac_digits = ""
        let mutable keep_point = false
        if not has_precision then {
            // Default precision is the exact value with trailing zeros trimmed.
            frac_digits = cdecimal_hex_trim_zeros(cdecimal_hex_nibbles(fraction, 13))
            if frac_digits.length() > 0 then {
                keep_point = true
            } else if strings.contains(flags, "#") then {
                keep_point = true
            }
        } else if precision == 0 then {
            // Round the fractional part to an integer with ties-to-even.
            let half = 2251799813685248
            let mutable increment = false
            if fraction > half then {
                increment = true
            } else if fraction == half and (lead % 2) != 0 then {
                increment = true
            }
            if increment then {
                lead += 1
            }
            if strings.contains(flags, "#") then {
                keep_point = true
            }
        } else if precision < 13 then {
            // Round to `precision` hexadecimal fraction digits, ties-to-even.
            let discarded = 52 - precision * 4
            let kept = fraction >> discarded
            let mask = (1 << discarded) - 1
            let remainder = fraction & mask
            let half = 1 << (discarded - 1)
            let mutable rounded = kept
            let mutable increment = false
            if remainder > half then {
                increment = true
            } else if remainder == half and (rounded % 2) != 0 then {
                increment = true
            }
            if increment then {
                rounded += 1
            }
            let limit = 1 << (precision * 4)
            if rounded >= limit then {
                rounded = 0
                lead += 1
            }
            frac_digits = cdecimal_hex_nibbles(rounded, precision)
            keep_point = true
        } else {
            frac_digits = cdecimal_hex_nibbles(fraction, 13)
            let mutable extra = precision - 13
            while extra > 0 {
                frac_digits = frac_digits + "0"
                extra -= 1
            }
            keep_point = true
        }
        body = "0x" + format.integer(lead)
        if keep_point then {
            body = body + "." + frac_digits
        }
        if exponent < 0 then {
            body = body + "p" + format.integer(exponent)
        } else {
            body = body + "p+" + format.integer(exponent)
        }
    }
    if uppercase then {
        body = strings.to_ascii_upper(body)
    }
    let slot = sign + body
    if width > slot.length() then {
        let missing = width - slot.length()
        if strings.contains(flags, "-") then {
            return slot + strings.repeat(" ", missing)
        }
        if strings.contains(flags, "0") and not is_nan and not is_inf then {
            // Zero padding goes after the sign and the 0x/0X base prefix.
            return sign + body[from 0 until 2] + strings.repeat("0", missing) + body[from 2 until body.length()]
        }
        return strings.repeat(" ", missing) + slot
    }
    return slot
}

// strfromd formats a double according to a printf-style format string
// (%[flags][width][.precision][f|F|e|E|g|G|a|A]) and returns the string.
function cdecimal_strfromd(value: float, format_text: string) -> Result<string, Error> {
    let n = format_text.length()
    if n == 0 or format_text[0] != '%' then {
        return Result.error(problem: errors.new(kind: ErrorKind.invalid_input, message: "cdecimal.strfromd: format must begin with %"))
    }
    let mutable pos = 1
    let mutable flags = ""
    while pos < n {
        let ch = format_text[pos]
        if ch == '-' or ch == '+' or ch == ' ' or ch == '#' or ch == '0' then {
            flags = flags + string(ch)
            pos += 1
        } else {
            break
        }
    }
    let mutable width = 0
    while pos < n {
        let code = format_text[pos] as integer
        if code >= 48 and code <= 57 then {
            width = width * 10 + (code - 48)
            pos += 1
        } else {
            break
        }
    }
    let mutable precision = 6
    let mutable has_precision = false
    if pos < n and format_text[pos] == '.' then {
        pos += 1
        has_precision = true
        precision = 0
        while pos < n {
            let code = format_text[pos] as integer
            if code >= 48 and code <= 57 then {
                precision = precision * 10 + (code - 48)
                pos += 1
            } else {
                break
            }
        }
    }
    if pos >= n then {
        return Result.error(problem: errors.new(kind: ErrorKind.invalid_input, message: "cdecimal.strfromd: missing conversion"))
    }
    let conversion = format_text[pos]
    pos += 1
    if pos != n then {
        return Result.error(problem: errors.new(kind: ErrorKind.invalid_input, message: "cdecimal.strfromd: trailing characters after conversion"))
    }
    if conversion == 'a' or conversion == 'A' then {
        return Result.ok(value: cdecimal_strfromd_hex(value, conversion, flags, width, precision, has_precision))
    }
    let mutable mut_special = 0
    if math.is_nan(value) then {
        mut_special = 1
    } else if math.is_infinite(value) then {
        mut_special = 2
    }
    let mutable body = ""
    if mut_special != 0 then {
        if mut_special == 1 then {
            body = "nan"
        } else if value < 0.0 then {
            body = "-inf"
        } else {
            body = "inf"
        }
        if conversion == 'F' or conversion == 'E' or conversion == 'G' then {
            body = strings.to_ascii_upper(body)
        }
    } else if conversion == 'f' or conversion == 'F' then {
        let mutable digits = 6
        if has_precision then {
            digits = precision
        }
        body = format.fixed(value, digits)
    } else if conversion == 'e' or conversion == 'E' then {
        let mutable digits = 6
        if has_precision then {
            digits = precision
        }
        body = format.scientific(value, digits)
    } else if conversion == 'g' or conversion == 'G' then {
        let mutable digits = 6
        if has_precision then {
            digits = precision
        }
        let mutable mut_sig = digits
        if mut_sig < 1 then {
            mut_sig = 1
        }
        if value == 0.0 then {
            body = "0"
        } else {
            let exponent = math.floor(math.log10(math.abs(value)))
            if exponent < -4.0 or exponent >= (mut_sig as float) then {
                body = format.scientific(value, mut_sig - 1)
                // strip trailing fraction zeros before the exponent
                let epos = strings.find(body, "e")
                when epos is {
                    Option.some(value: at) => {
                        let head = body[from 0 until at]
                        let tail = body[from at until body.length()]
                        let mutable mut_end = head.length()
                        while mut_end > 0 and head[mut_end - 1] == '0' {
                            mut_end -= 1
                        }
                        if mut_end > 0 and head[mut_end - 1] == '.' then {
                            mut_end -= 1
                        }
                        body = head[from 0 until mut_end] + tail
                    }
                    Option.none => { }
                }
            } else {
                let mutable mut_fd = mut_sig - 1 - (exponent as integer)
                if mut_fd < 0 then {
                    mut_fd = 0
                }
                body = format.fixed(value, mut_fd)
                if not strings.contains(flags, "#") then {
                    let mutable mut_end = body.length()
                    while mut_end > 0 and body[mut_end - 1] == '0' {
                        mut_end -= 1
                    }
                    if mut_end > 0 and body[mut_end - 1] == '.' then {
                        mut_end -= 1
                    }
                    body = body[from 0 until mut_end]
                }
            }
        }
    } else {
        return Result.error(problem: errors.new(kind: ErrorKind.invalid_input, message: "cdecimal.strfromd: unsupported conversion"))
    }
    let mutable mut_special2 = 0
    if math.is_nan(value) then {
        mut_special2 = 1
    } else if math.is_infinite(value) then {
        mut_special2 = 2
    }
    if mut_special2 == 0 then {
        if not strings.starts_with(body, "-") then {
            if strings.contains(flags, "+") then {
                body = "+" + body
            } else if strings.contains(flags, " ") then {
                body = " " + body
            }
        }
    }
    if conversion == 'F' or conversion == 'E' or conversion == 'G' then {
        body = strings.to_ascii_upper(body)
    }
    if width > body.length() then {
        let missing = width - body.length()
        if strings.contains(flags, "-") then {
            body = body + strings.repeat(" ", missing)
        } else if strings.contains(flags, "0") and mut_special2 == 0 then {
            body = strings.repeat("0", missing) + body
        } else {
            body = strings.repeat(" ", missing) + body
        }
    }
    return Result.ok(value: body)
}


// ---- strfromd family (double -> string, C23 strfromd/strfromf/strfroml) ----

function cdecimal_strfromd128(value: float, format_text: string) -> Result<string, Error> {
    return cdecimal_strfromd(value, format_text)
}

function cdecimal_strfromd32(value: float, format_text: string) -> Result<string, Error> {
    return cdecimal_strfromd(value, format_text)
}

function cdecimal_strfromd64(value: float, format_text: string) -> Result<string, Error> {
    return cdecimal_strfromd(value, format_text)
}

function cdecimal_strfromdn(value: float, format_text: string) -> Result<string, Error> {
    return cdecimal_strfromd(value, format_text)
}

function cdecimal_strfromdnx(value: float, format_text: string) -> Result<string, Error> {
    return cdecimal_strfromd(value, format_text)
}

function cdecimal_strfromfn(value: float, format_text: string) -> Result<string, Error> {
    return cdecimal_strfromd(value, format_text)
}

function cdecimal_strfromfnx(value: float, format_text: string) -> Result<string, Error> {
    return cdecimal_strfromd(value, format_text)
}

function cdecimal_strfromencbindn(value: float, format_text: string) -> Result<string, Error> {
    return cdecimal_strfromd(value, format_text)
}

function cdecimal_strfromencdecdn(value: float, format_text: string) -> Result<string, Error> {
    return cdecimal_strfromd(value, format_text)
}

function cdecimal_strfromencfn(value: float, format_text: string) -> Result<string, Error> {
    return cdecimal_strfromd(value, format_text)
}

// ---- tgmath decimal-and-floating mixed wrappers ---------------------------
// C23 <tgmath.h> dadd/dsub/dmul/ddiv/dfma/dsqrt apply decimal-floating
// arithmetic; the X generic names are cdecimal.add/sub/mul/div/fma/sqrt (and
// d32_*/d64_* above for the narrower formats).

function cdecimal_dadd(a: CDecimal, b: CDecimal) -> CDecimal {
    return cdecimal_add(a, b)
}

function cdecimal_dsub(a: CDecimal, b: CDecimal) -> CDecimal {
    return cdecimal_sub(a, b)
}

function cdecimal_dmul(a: CDecimal, b: CDecimal) -> CDecimal {
    return cdecimal_mul(a, b)
}

function cdecimal_ddiv(a: CDecimal, b: CDecimal) -> CDecimal {
    return cdecimal_div(a, b)
}

function cdecimal_dfma(a: CDecimal, b: CDecimal, c: CDecimal) -> CDecimal {
    return cdecimal_fma(a, b, c)
}

function cdecimal_dsqrt(a: CDecimal) -> CDecimal {
    return cdecimal_sqrt(a)
}
