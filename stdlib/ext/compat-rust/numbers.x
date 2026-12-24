// X standard library: numeric wrapper helpers (module numbers)
//
// Rust's core::num types NonZero<T>, Wrapping<T>, Saturating<T> add
// invariants or arithmetic policies around a primitive integer.  X integers
// are signed 64-bit values, so this module implements the same capabilities
// as functions over `integer`: NonZero constructors reject zero and expose
// the underlying value, Wrapping/Saturating helpers delegate to math.*, and
// FpCategory classifies floats with the same codes as math.fpclassify.
// Helper aliases let the coverage table refer to the corresponding wrapper
// types where only the value-level capability exists.

module numbers

import bits
import bytes
import errors
import limits
import math
import os
import parse
import strings

alias NonZero = integer
alias NonZeroI8 = integer
alias NonZeroI16 = integer
alias NonZeroI32 = integer
alias NonZeroI64 = integer
alias NonZeroI128 = integer
alias NonZeroIsize = integer
alias NonZeroU8 = integer
alias NonZeroU16 = integer
alias NonZeroU32 = integer
alias NonZeroU64 = integer
alias NonZeroU128 = integer
alias NonZeroUsize = integer
alias Wrapping = integer
alias Saturating = integer
alias FpCategory = integer
alias IntErrorKind = integer

constant NUMBERS_FP_CATEGORY_NAN = 0
constant NUMBERS_FP_CATEGORY_INFINITE = 1
constant NUMBERS_FP_CATEGORY_ZERO = 2
constant NUMBERS_FP_CATEGORY_SUBNORMAL = 3
constant NUMBERS_FP_CATEGORY_NORMAL = 4

constant NUMBERS_INT_ERROR_EMPTY = 0
constant NUMBERS_INT_ERROR_INVALID_DIGIT = 1
constant NUMBERS_INT_ERROR_POS_OVERFLOW = 2
constant NUMBERS_INT_ERROR_NEG_OVERFLOW = 3
constant NUMBERS_INT_ERROR_ZERO = 4
constant NUMBERS_INT_ERROR_NOT_A_POWER_OF_TWO = 5

function numbers_fp_category(x: float) -> integer {
    if math.is_nan(x) then { return NUMBERS_FP_CATEGORY_NAN }
    if math.is_infinite(x) then { return NUMBERS_FP_CATEGORY_INFINITE }
    if x == 0.0 then { return NUMBERS_FP_CATEGORY_ZERO }
    if math.is_subnormal(x) then { return NUMBERS_FP_CATEGORY_SUBNORMAL }
    return NUMBERS_FP_CATEGORY_NORMAL
}

function numbers_fp_category_classify(x: float) -> integer {
    return numbers_fp_category(x)
}

function numbers_nonzero_new(value: integer) -> Option<integer> {
    if value == 0 then {
        return Option.none
    }
    return Option.some(value: value)
}

function numbers_nonzero_new_unchecked(value: integer) -> integer {
    return value
}

function numbers_nonzero_get(value: integer) -> integer {
    if value == 0 then {
        _runtime_fail("numbers.nonzero_get: value is zero")
    }
    return value
}

function numbers_nonzero_from_str_radix(text: string, radix: integer) -> Option<integer> {
    let parsed = parse.integer(text, radix)
    when parsed is {
        Result.ok(value: value) => {
            if value == 0 then {
                return Option.none
            }
            return Option.some(value: value)
        }
        Result.error(problem: e) => {
            return Option.none
        }
    }
}

function numbers_nonzero_from_ascii_bytes(data: Bytes, radix: integer) -> Option<integer> {
    let text = bytes.to_string(data)
    when text is {
        Result.ok(value: value) => {
            return numbers_nonzero_from_str_radix(value, radix)
        }
        Result.error(problem: e) => {
            return Option.none
        }
    }
}

function numbers_nonzero_from_mut(value: Option<integer>) -> Option<integer> {
    when value is {
        Option.some(value: inner) => {
            if inner == 0 then { return Option.none }
            return Option.some(value: inner)
        }
        Option.none => { return Option.none }
    }
}

function numbers_endian_swap(value: integer, width: integer) -> integer {
    let big = os.platform().endian == "big"
    if width == 16 then {
        if big then { return value }
        return bits.swap_bytes_u16(value)
    }
    if width == 32 then {
        if big then { return value }
        return bits.swap_bytes_u32(value)
    }
    if big then { return value }
    return bits.swap_bytes_u64(value)
}

function numbers_to_be(value: integer, width: integer) -> integer {
    return numbers_endian_swap(value, width)
}

function numbers_to_le(value: integer, width: integer) -> integer {
    return numbers_endian_swap(value, width)
}

function numbers_from_be(value: integer, width: integer) -> integer {
    return numbers_endian_swap(value, width)
}

function numbers_from_le(value: integer, width: integer) -> integer {
    return numbers_endian_swap(value, width)
}

function numbers_nonzero_checked_add(a: integer, b: integer) -> Option<integer> {
    let sum = math.checked_add(a, b)
    when sum is {
        Option.none => { return Option.none }
        Option.some(value: value) => {
            if value == 0 then { return Option.none }
            return Option.some(value: value)
        }
    }
}

function numbers_nonzero_checked_mul(a: integer, b: integer) -> Option<integer> {
    let product = math.checked_mul(a, b)
    when product is {
        Option.none => { return Option.none }
        Option.some(value: value) => {
            if value == 0 then { return Option.none }
            return Option.some(value: value)
        }
    }
}

function numbers_nonzero_checked_neg(a: integer) -> Option<integer> {
    let negated = math.checked_negate(a)
    when negated is {
        Option.none => { return Option.none }
        Option.some(value: value) => {
            if value == 0 then { return Option.none }
            return Option.some(value: value)
        }
    }
}

function numbers_nonzero_checked_abs(a: integer) -> Option<integer> {
    let magnitude = math.checked_abs(a)
    when magnitude is {
        Option.none => { return Option.none }
        Option.some(value: value) => {
            if value == 0 then { return Option.none }
            return Option.some(value: value)
        }
    }
}

function numbers_nonzero_checked_pow(base: integer, exponent: integer) -> Option<integer> {
    let powered = math.checked_pow(base, exponent)
    when powered is {
        Option.none => { return Option.none }
        Option.some(value: value) => {
            if value == 0 then { return Option.none }
            return Option.some(value: value)
        }
    }
}

function numbers_nonzero_checked_next_power_of_two(value: integer) -> Option<integer> {
    if value <= 0 then {
        return Option.none
    }
    if value > (limits.INTEGER_MAX / 2) + 1 then {
        return Option.none
    }
    let powered = bits.next_power_of_two(value)
    if powered <= 0 then { return Option.none }
    return Option.some(value: powered)
}

function numbers_nonzero_unchecked_add(a: integer, b: integer) -> integer {
    return math.wrapping_add(a, b)
}

function numbers_nonzero_unchecked_mul(a: integer, b: integer) -> integer {
    return math.wrapping_mul(a, b)
}

function numbers_nonzero_saturating_add(a: integer, b: integer) -> integer {
    let result = math.saturating_add(a, b)
    if result == 0 then { return 1 }
    return result
}

function numbers_nonzero_saturating_mul(a: integer, b: integer) -> integer {
    let result = math.saturating_mul(a, b)
    if result == 0 then { return 1 }
    return result
}

function numbers_nonzero_saturating_abs(a: integer) -> integer {
    let result = math.saturating_abs(a)
    if result == 0 then { return 1 }
    return result
}

function numbers_nonzero_saturating_neg(a: integer) -> integer {
    let result = math.saturating_negate(a)
    if result == 0 then { return 1 }
    return result
}

function numbers_nonzero_saturating_pow(base: integer, exponent: integer) -> integer {
    let result = math.saturating_pow(base, exponent)
    if result == 0 then { return 1 }
    return result
}

function numbers_nonzero_wrapping_abs(a: integer) -> integer {
    return math.wrapping_abs(a)
}

function numbers_nonzero_wrapping_neg(a: integer) -> integer {
    return math.wrapping_negate(a)
}

function numbers_nonzero_unsigned_abs(a: integer) -> integer {
    return math.wrapping_abs(a)
}

function numbers_nonzero_overflowing_abs(a: integer) -> (integer, boolean) {
    return math.overflowing_abs(a)
}

function numbers_nonzero_overflowing_neg(a: integer) -> (integer, boolean) {
    return math.overflowing_negate(a)
}

function numbers_int_error_kind(text: string, base: integer) -> integer {
    if text.length() == 0 then {
        return NUMBERS_INT_ERROR_EMPTY
    }
    let parsed = parse.integer(text, base)
    when parsed is {
        Result.ok(value: value) => {
            if value == 0 then {
                return NUMBERS_INT_ERROR_ZERO
            }
            return 0
        }
        Result.error(problem: e) => {
            if e.kind == ErrorKind.out_of_range then {
                if text.length() > 0 and text[0] == '-' then {
                    return NUMBERS_INT_ERROR_NEG_OVERFLOW
                }
                return NUMBERS_INT_ERROR_POS_OVERFLOW
            }
            return NUMBERS_INT_ERROR_INVALID_DIGIT
        }
    }
}

function numbers_wrapping_new(value: integer) -> integer {
    return value
}

function numbers_wrapping_get(value: integer) -> integer {
    return value
}

function numbers_saturating_new(value: integer) -> integer {
    return value
}

function numbers_saturating_get(value: integer) -> integer {
    return value
}

function numbers_parse_radix(text: string, radix: integer) -> Option<integer> {
    let parsed = parse.integer(text, radix)
    when parsed is {
        Result.ok(value: value) => { return Option.some(value: value) }
        Result.error(problem: e) => { return Option.none }
    }
}
