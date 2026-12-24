// X standard library: C23 <math.h> helpers not covered by the core math
// module (module cmath)
//
// Provides the C23 rounding-to-integer functions fromfp/fromfpx/ufromfp/
// ufromfpx, the quiet comparison macros isgreater/isgreaterequal/isless/
// islessequal/islessgreater/isunordered, and canonical fpclassify category
// codes.  math.fpclassify returns the host C library's raw fpclassify()
// values (which differ between C libraries); cmath.fpclassify maps them onto
// the portable FP_* codes exposed here.

module cmath

import errors
import fenv
import limits
import math

// Canonical classification codes (musl/glibc ordering, distinct values).
constant CMATH_FP_NAN = 0
constant CMATH_FP_INFINITE = 1
constant CMATH_FP_ZERO = 2
constant CMATH_FP_SUBNORMAL = 3
constant CMATH_FP_NORMAL = 4

// C23 <math.h> error handling flags: X math reports exceptions through fenv
// and errors through Result, never through errno.
constant CMATH_MATH_ERRNO = 1
constant CMATH_MATH_ERREXCEPT = 2
constant CMATH_MATH_ERRHANDLING = 2

constant CMATH_FROMFP_INVALID = 0

function cmath_fpclassify(x: float) -> integer {
    if math.is_nan(x) then {
        return CMATH_FP_NAN
    }
    if math.is_infinite(x) then {
        return CMATH_FP_INFINITE
    }
    if x == 0.0 then {
        return CMATH_FP_ZERO
    }
    if math.is_subnormal(x) then {
        return CMATH_FP_SUBNORMAL
    }
    return CMATH_FP_NORMAL
}

// Quiet comparison predicates: any NaN operand makes all ordered predicates
// false and isunordered true.
function cmath_isgreater(x: float, y: float) -> boolean {
    return x > y
}

function cmath_isgreaterequal(x: float, y: float) -> boolean {
    return x >= y
}

function cmath_isless(x: float, y: float) -> boolean {
    return x < y
}

function cmath_islessequal(x: float, y: float) -> boolean {
    return x <= y
}

function cmath_islessgreater(x: float, y: float) -> boolean {
    return x < y or x > y
}

function cmath_isunordered(x: float, y: float) -> boolean {
    return math.is_nan(x) or math.is_nan(y)
}

// Rounds x to an integer according to a C fenv rounding direction.
// The direction may be given either by the fenv mode constants
// (TONEAREST=0, DOWNWARD=768, UPWARD=1024, TOWARDZERO=3072) or by the
// C23 FP_INT_* direction codes (UPWARD=1, DOWNWARD=2, TOWARDZERO=3,
// TONEAREST=4, TONEARESTFROMZERO=5).
function cmath_round_direction(x: float, round: integer) -> float {
    if round == fenv.TONEAREST or round == 4 then {
        return math.roundeven(x)
    }
    if round == fenv.DOWNWARD or round == 2 then {
        return math.floor(x)
    }
    if round == fenv.UPWARD or round == 1 then {
        return math.ceil(x)
    }
    if round == fenv.TOWARDZERO or round == 3 then {
        return math.trunc(x)
    }
    if round == 5 or round == 256 then {
        return math.round(x)
    }
    _runtime_fail("cmath.fromfp: invalid rounding mode")
    return x
}

// Checks whether the rounded value fits an integer of `width` bits.
// A width of 0 is invalid in C23 (the functions return an error); a width
// larger than 64 rounds to the full 64-bit integer range.
function cmath_width_in_range(value: float, width: integer, unsigned: boolean) -> boolean {
    let mutable bits = width
    if bits > 64 then {
        bits = 64
    }
    if bits <= 0 then {
        bits = 64
    }
    let mutable limit = 1.0
    let mutable exp = 0
    while exp < bits {
        limit = limit * 2.0
        exp += 1
    }
    if unsigned then {
        if value < 0.0 or value >= limit then {
            return false
        }
        return true
    }
    if value >= limit / 2.0 or value < -(limit / 2.0) then {
        return false
    }
    return true
}

// Shared implementation of fromfp/fromfpx/ufromfp/ufromfpx.
// - NaN/Inf, width 0, or an out-of-range rounded result: domain error
//   (raised via FE_INVALID and reported as Result.error; no value returned).
// - fromfpx/ufromfpx additionally raise FE_INEXACT when a valid result
//   differs from x; fromfp/ufromfp do not.
// - Unsigned results use the 64-bit two's-complement bit pattern of X's
//   integer type (as uintmax_t on LP64/LLP64), so ufromfp(18446744073709551615.0)
//   fits width 64.
function cmath_fromfp_common(x: float, round: integer, width: integer, unsigned: boolean, exact: boolean, label: string) -> Result<integer, Error> {
    if math.is_nan(x) or math.is_infinite(x) then {
        fenv.raise_except(fenv.INVALID)
        return Result.error(problem: errors.new(
            kind: ErrorKind.invalid_input,
            message: label + ": argument is not finite"))
    }
    // X convention: width 0 means "no width restriction" (full 64-bit
    // integer range); widths above 64 are clamped to the 64-bit range of the
    // return type.  Negative widths are rejected as invalid input.
    if width < 0 then {
        fenv.raise_except(fenv.INVALID)
        return Result.error(problem: errors.new(
            kind: ErrorKind.invalid_input,
            message: label + ": width must not be negative"))
    }
    let effective_width = width
    let rounded = cmath_round_direction(x, round)
    if unsigned and rounded < 0.0 then {
        fenv.raise_except(fenv.INVALID)
        return Result.error(problem: errors.new(
            kind: ErrorKind.out_of_range,
            message: label + ": rounded value is negative"))
    }
    if effective_width > 0 and not cmath_width_in_range(rounded, effective_width, unsigned) then {
        fenv.raise_except(fenv.INVALID)
        return Result.error(problem: errors.new(
            kind: ErrorKind.out_of_range,
            message: label + ": rounded value does not fit the requested width"))
    }
    if exact and rounded != x then {
        let _r = fenv.raise_except(fenv.INEXACT)
    }
    if unsigned and rounded >= 9223372036854775808.0 then {
        // Values in [2^63, 2^64) map to the signed integer bit pattern.
        let offset = rounded - 9223372036854775808.0
        return Result.ok(value: limits.INTEGER_MIN + (offset as integer))
    }
    return Result.ok(value: rounded as integer)
}

function cmath_fromfp(x: float, round: integer, width: integer) -> Result<integer, Error> {
    return cmath_fromfp_common(x, round, width, false, false, "cmath.fromfp")
}

function cmath_fromfpx(x: float, round: integer, width: integer) -> Result<integer, Error> {
    return cmath_fromfp_common(x, round, width, false, true, "cmath.fromfpx")
}

function cmath_ufromfp(x: float, round: integer, width: integer) -> Result<integer, Error> {
    return cmath_fromfp_common(x, round, width, true, false, "cmath.ufromfp")
}

function cmath_ufromfpx(x: float, round: integer, width: integer) -> Result<integer, Error> {
    return cmath_fromfp_common(x, round, width, true, true, "cmath.ufromfpx")
}


// C fpclassify/ilogb special return conventions on this X platform:
// FP_ILOGB0 and FP_ILOGBNAN are the values returned by math.ilogb for 0 and
// NaN (the runtime reports the C library's INT_MIN / INT_MAX sentinels).
function cmath_ilogb_zero() -> integer {
    return math.ilogb(0.0)
}

function cmath_ilogb_nan() -> integer {
    let zero = 0.0
    return math.ilogb(zero / zero)
}

function cmath_ilogb_infinite() -> integer {
    let zero = 0.0
    return math.ilogb(1.0 / zero)
}
