// X standard library: fixed-width integer arithmetic helpers (module intops)
//
// Rust exposes width-specific integer methods on u8..u64, i8..i64, isize and
// usize.  X integers are signed 64-bit values, so this module implements the
// same width-aware operations as functions taking an explicit width (8, 16,
// 32 or 64) and signedness flag.  Unsigned values narrower than 64 bits are
// represented as non-negative X integers; 64-bit unsigned values use the
// signed 64-bit bit pattern (so u64::MAX is -1).  Checked, wrapping, saturating
// and overflowing variants follow Rust's semantics within those bounds.

module intops

import bits
import bytes
import limits
import math
import parse
import strings

constant INTOPS_U128_BITS = 128
constant INTOPS_I128_BITS = 128
constant INTOPS_U128_MAX_LIMBS = 2

function intops_bits_mask(width: integer) -> integer {
    if width <= 0 then { return 0 }
    if width >= 64 then { return -1 }
    return (1 << width) - 1
}

function intops_min_value(width: integer, signed: boolean) -> integer {
    if not signed or width <= 0 then { return 0 }
    if width >= 64 then { return limits.INTEGER_MIN }
    return -(1 << (width - 1))
}

function intops_max_value(width: integer, signed: boolean) -> integer {
    if not signed then {
        if width >= 64 then { return -1 }
        if width <= 0 then { return 0 }
        return intops_bits_mask(width)
    }
    if width >= 64 then { return limits.INTEGER_MAX }
    if width <= 0 then { return 0 }
    return (1 << (width - 1)) - 1
}

function intops_fits(value: integer, width: integer, signed: boolean) -> boolean {
    if width >= 64 then {
        if signed then { return true }
        return value >= 0
    }
    return value >= intops_min_value(width, signed) and value <= intops_max_value(width, signed)
}

function intops_normalize(value: integer, width: integer, signed: boolean) -> integer {
    if width >= 64 then { return value }
    if width <= 0 then { return 0 }
    let masked = value & intops_bits_mask(width)
    if signed and (masked & (1 << (width - 1))) != 0 then {
        return masked - (1 << width)
    }
    return masked
}

function intops_checked_add(a: integer, b: integer, width: integer, signed: boolean) -> Option<integer> {
    let x = intops_normalize(a, width, signed)
    let y = intops_normalize(b, width, signed)
    if width >= 64 and not signed then {
        let (result, carry) = bits.add(x, y)
        if carry != 0 then { return Option.none }
        return Option.some(value: result)
    }
    let sum = math.checked_add(x, y)
    when sum is {
        Option.none => { return Option.none }
        Option.some(value: v) => {
            if intops_fits(v, width, signed) then { return Option.some(value: v) }
            return Option.none
        }
    }
}

function intops_checked_sub(a: integer, b: integer, width: integer, signed: boolean) -> Option<integer> {
    let x = intops_normalize(a, width, signed)
    let y = intops_normalize(b, width, signed)
    if width >= 64 and not signed then {
        let (result, borrow) = bits.sub(x, y)
        if borrow != 0 then { return Option.none }
        return Option.some(value: result)
    }
    let diff = math.checked_sub(x, y)
    when diff is {
        Option.none => { return Option.none }
        Option.some(value: v) => {
            if intops_fits(v, width, signed) then { return Option.some(value: v) }
            return Option.none
        }
    }
}

function intops_checked_mul(a: integer, b: integer, width: integer, signed: boolean) -> Option<integer> {
    let x = intops_normalize(a, width, signed)
    let y = intops_normalize(b, width, signed)
    if width >= 64 and not signed then {
        let (low, high) = bits.mul(x, y)
        if high != 0 then { return Option.none }
        return Option.some(value: low)
    }
    let product = math.checked_mul(x, y)
    when product is {
        Option.none => { return Option.none }
        Option.some(value: v) => {
            if intops_fits(v, width, signed) then { return Option.some(value: v) }
            return Option.none
        }
    }
}

function intops_checked_div(a: integer, b: integer, width: integer, signed: boolean) -> Option<integer> {
    let x = intops_normalize(a, width, signed)
    let y = intops_normalize(b, width, signed)
    if y == 0 then { return Option.none }
    if width >= 64 and not signed then {
        let (quotient, remainder) = bits.div(x, y)
        return Option.some(value: quotient)
    }
    if signed and x == intops_min_value(width, signed) and y == -1 then {
        return Option.none
    }
    let quotient = math.checked_div(x, y)
    when quotient is {
        Option.none => { return Option.none }
        Option.some(value: v) => {
            return Option.some(value: intops_normalize(v, width, signed))
        }
    }
}

function intops_checked_rem(a: integer, b: integer, width: integer, signed: boolean) -> Option<integer> {
    let x = intops_normalize(a, width, signed)
    let y = intops_normalize(b, width, signed)
    if y == 0 then { return Option.none }
    if width >= 64 and not signed then {
        return Option.some(value: bits.rem(x, y))
    }
    if signed and x == intops_min_value(width, signed) and y == -1 then {
        return Option.none
    }
    let remainder = math.checked_rem(x, y)
    when remainder is {
        Option.none => { return Option.none }
        Option.some(value: v) => {
            return Option.some(value: intops_normalize(v, width, signed))
        }
    }
}

function intops_checked_neg(a: integer, width: integer, signed: boolean) -> Option<integer> {
    let x = intops_normalize(a, width, signed)
    if signed then {
        if x == intops_min_value(width, signed) then { return Option.none }
        return Option.some(value: intops_normalize(-x, width, signed))
    }
    if width >= 64 then {
        let (result, borrow) = bits.sub(0, x)
        return Option.some(value: result)
    }
    return Option.some(value: intops_normalize(0 - x, width, false))
}

function intops_checked_abs(a: integer, width: integer, signed: boolean) -> Option<integer> {
    let x = intops_normalize(a, width, signed)
    if not signed then {
        return Option.some(value: x)
    }
    if x == intops_min_value(width, signed) then { return Option.none }
    if x < 0 then { return Option.some(value: -x) }
    return Option.some(value: x)
}

function intops_checked_pow(base: integer, exponent: integer, width: integer, signed: boolean) -> Option<integer> {
    if exponent < 0 then { return Option.none }
    let x = intops_normalize(base, width, signed)
    if exponent == 0 then { return Option.some(value: intops_normalize(1, width, signed)) }
    if x == 0 then { return Option.some(value: 0) }
    if x == 1 then { return Option.some(value: intops_normalize(1, width, signed)) }
    if signed and x == -1 then {
        if exponent % 2 == 0 then { return Option.some(value: 1) }
        return Option.some(value: intops_normalize(-1, width, signed))
    }
    let mutable result = intops_normalize(1, width, signed)
    let mutable index = 0
    while index < exponent {
        let next = intops_checked_mul(result, x, width, signed)
        when next is {
            Option.none => { return Option.none }
            Option.some(value: v) => { result = v }
        }
        index += 1
    }
    return Option.some(value: result)
}

function intops_checked_shl(a: integer, shift: integer, width: integer, signed: boolean) -> Option<integer> {
    if shift < 0 or shift >= width then { return Option.none }
    let x = intops_normalize(a, width, signed)
    return Option.some(value: intops_normalize(x << shift, width, signed))
}

function intops_checked_shr(a: integer, shift: integer, width: integer, signed: boolean) -> Option<integer> {
    if shift < 0 or shift >= width then { return Option.none }
    let x = intops_normalize(a, width, signed)
    if not signed and width >= 64 then {
        return Option.some(value: intops_shift_logical(x, shift))
    }
    return Option.some(value: intops_normalize(x >> shift, width, signed))
}

function intops_wrapping_add(a: integer, b: integer, width: integer, signed: boolean) -> integer {
    let x = intops_normalize(a, width, signed)
    let y = intops_normalize(b, width, signed)
    if width >= 64 and not signed then {
        let (result, carry) = bits.add(x, y)
        return result
    }
    return intops_normalize(math.wrapping_add(x, y), width, signed)
}

function intops_wrapping_sub(a: integer, b: integer, width: integer, signed: boolean) -> integer {
    let x = intops_normalize(a, width, signed)
    let y = intops_normalize(b, width, signed)
    if width >= 64 and not signed then {
        let (result, borrow) = bits.sub(x, y)
        return result
    }
    return intops_normalize(math.wrapping_sub(x, y), width, signed)
}

function intops_wrapping_mul(a: integer, b: integer, width: integer, signed: boolean) -> integer {
    let x = intops_normalize(a, width, signed)
    let y = intops_normalize(b, width, signed)
    if width >= 64 and not signed then {
        let (low, high) = bits.mul(x, y)
        return low
    }
    return intops_normalize(math.wrapping_mul(x, y), width, signed)
}

function intops_wrapping_neg(a: integer, width: integer, signed: boolean) -> integer {
    return intops_wrapping_sub(0, a, width, signed)
}

function intops_wrapping_div(a: integer, b: integer, width: integer, signed: boolean) -> integer {
    let x = intops_normalize(a, width, signed)
    let y = intops_normalize(b, width, signed)
    if y == 0 then { return 0 }
    if width >= 64 and not signed then {
        let (quotient, remainder) = bits.div(x, y)
        return quotient
    }
    if signed and x == intops_min_value(width, signed) and y == -1 then {
        return x
    }
    return intops_normalize(x / y, width, signed)
}

function intops_wrapping_rem(a: integer, b: integer, width: integer, signed: boolean) -> integer {
    let x = intops_normalize(a, width, signed)
    let y = intops_normalize(b, width, signed)
    if y == 0 then { return 0 }
    if width >= 64 and not signed then {
        return bits.rem(x, y)
    }
    if signed and x == intops_min_value(width, signed) and y == -1 then {
        return 0
    }
    return intops_normalize(x % y, width, signed)
}

function intops_wrapping_pow(base: integer, exponent: integer, width: integer, signed: boolean) -> integer {
    if exponent < 0 then { return 0 }
    let x = intops_normalize(base, width, signed)
    let mutable result = intops_normalize(1, width, signed)
    let mutable factor = x
    let mutable remaining = exponent
    while remaining > 0 {
        if (remaining & 1) == 1 then {
            result = intops_wrapping_mul(result, factor, width, signed)
        }
        remaining = remaining >> 1
        if remaining > 0 then {
            factor = intops_wrapping_mul(factor, factor, width, signed)
        }
    }
    return result
}

function intops_wrapping_shl(a: integer, shift: integer, width: integer, signed: boolean) -> integer {
    if shift < 0 then { return intops_wrapping_shl(a, shift + width, width, signed) }
    let count = shift % width
    let x = intops_normalize(a, width, signed)
    return intops_normalize(x << count, width, signed)
}

function intops_wrapping_shr(a: integer, shift: integer, width: integer, signed: boolean) -> integer {
    if shift < 0 then { return intops_wrapping_shr(a, shift + width, width, signed) }
    let count = shift % width
    let x = intops_normalize(a, width, signed)
    if not signed and width >= 64 then {
        return intops_shift_logical(x, count)
    }
    return intops_normalize(x >> count, width, signed)
}

function intops_saturating_add(a: integer, b: integer, width: integer, signed: boolean) -> integer {
    let checked = intops_checked_add(a, b, width, signed)
    when checked is {
        Option.some(value: v) => { return v }
        Option.none => {
            let x = intops_normalize(a, width, signed)
            let y = intops_normalize(b, width, signed)
            if y >= 0 then { return intops_max_value(width, signed) }
            return intops_min_value(width, signed)
        }
    }
}

function intops_saturating_sub(a: integer, b: integer, width: integer, signed: boolean) -> integer {
    let checked = intops_checked_sub(a, b, width, signed)
    when checked is {
        Option.some(value: v) => { return v }
        Option.none => {
            let x = intops_normalize(a, width, signed)
            let y = intops_normalize(b, width, signed)
            if y >= 0 then { return intops_min_value(width, signed) }
            return intops_max_value(width, signed)
        }
    }
}

function intops_saturating_mul(a: integer, b: integer, width: integer, signed: boolean) -> integer {
    let checked = intops_checked_mul(a, b, width, signed)
    when checked is {
        Option.some(value: v) => { return v }
        Option.none => {
            let x = intops_normalize(a, width, signed)
            let y = intops_normalize(b, width, signed)
            let negative = (x < 0) != (y < 0)
            if negative then { return intops_min_value(width, signed) }
            return intops_max_value(width, signed)
        }
    }
}

function intops_saturating_neg(a: integer, width: integer, signed: boolean) -> integer {
    if not signed then { return 0 }
    let checked = intops_checked_neg(a, width, signed)
    when checked is {
        Option.some(value: v) => { return v }
        Option.none => { return intops_max_value(width, signed) }
    }
}

function intops_saturating_abs(a: integer, width: integer, signed: boolean) -> integer {
    if not signed then { return intops_normalize(a, width, false) }
    let checked = intops_checked_abs(a, width, signed)
    when checked is {
        Option.some(value: v) => { return v }
        Option.none => { return intops_max_value(width, signed) }
    }
}

function intops_saturating_pow(base: integer, exponent: integer, width: integer, signed: boolean) -> integer {
    if exponent < 0 then { return 0 }
    let x = intops_normalize(base, width, signed)
    if exponent == 0 then { return intops_normalize(1, width, signed) }
    if x == 0 then { return 0 }
    if x == 1 then { return intops_normalize(1, width, signed) }
    if signed and x == -1 then {
        if exponent % 2 == 0 then { return 1 }
        return intops_normalize(-1, width, signed)
    }
    let mutable result = intops_normalize(1, width, signed)
    let mutable index = 0
    while index < exponent {
        let next = intops_checked_mul(result, x, width, signed)
        when next is {
            Option.some(value: v) => { result = v }
            Option.none => {
                if x < 0 and exponent % 2 == 1 then {
                    return intops_min_value(width, signed)
                }
                return intops_max_value(width, signed)
            }
        }
        index += 1
    }
    return result
}

function intops_saturating_div(a: integer, b: integer, width: integer, signed: boolean) -> integer {
    let checked = intops_checked_div(a, b, width, signed)
    when checked is {
        Option.some(value: v) => { return v }
        Option.none => {
            let x = intops_normalize(a, width, signed)
            let y = intops_normalize(b, width, signed)
            if y == 0 then {
                if x >= 0 then { return intops_max_value(width, signed) }
                return intops_min_value(width, signed)
            }
            if signed then { return intops_max_value(width, signed) }
            return intops_max_value(width, signed)
        }
    }
}

function intops_overflowing_add(a: integer, b: integer, width: integer, signed: boolean) -> (integer, boolean) {
    let checked = intops_checked_add(a, b, width, signed)
    let wrapped = intops_wrapping_add(a, b, width, signed)
    when checked is {
        Option.some(value: v) => { return (v, false) }
        Option.none => { return (wrapped, true) }
    }
}

function intops_overflowing_sub(a: integer, b: integer, width: integer, signed: boolean) -> (integer, boolean) {
    let checked = intops_checked_sub(a, b, width, signed)
    let wrapped = intops_wrapping_sub(a, b, width, signed)
    when checked is {
        Option.some(value: v) => { return (v, false) }
        Option.none => { return (wrapped, true) }
    }
}

function intops_overflowing_mul(a: integer, b: integer, width: integer, signed: boolean) -> (integer, boolean) {
    let checked = intops_checked_mul(a, b, width, signed)
    let wrapped = intops_wrapping_mul(a, b, width, signed)
    when checked is {
        Option.some(value: v) => { return (v, false) }
        Option.none => { return (wrapped, true) }
    }
}

function intops_overflowing_neg(a: integer, width: integer, signed: boolean) -> (integer, boolean) {
    let checked = intops_checked_neg(a, width, signed)
    let wrapped = intops_wrapping_neg(a, width, signed)
    when checked is {
        Option.some(value: v) => { return (v, false) }
        Option.none => { return (wrapped, true) }
    }
}

function intops_overflowing_abs(a: integer, width: integer, signed: boolean) -> (integer, boolean) {
    let checked = intops_checked_abs(a, width, signed)
    when checked is {
        Option.some(value: v) => { return (v, false) }
        Option.none => { return (intops_wrapping_neg(a, width, signed), true) }
    }
}

function intops_overflowing_div(a: integer, b: integer, width: integer, signed: boolean) -> (integer, boolean) {
    let checked = intops_checked_div(a, b, width, signed)
    when checked is {
        Option.some(value: v) => { return (v, false) }
        Option.none => {
            let x = intops_normalize(a, width, signed)
            let y = intops_normalize(b, width, signed)
            if y == 0 then {
                if x >= 0 then { return (intops_max_value(width, signed), true) }
                return (intops_min_value(width, signed), true)
            }
            return (x, true)
        }
    }
}

function intops_overflowing_rem(a: integer, b: integer, width: integer, signed: boolean) -> (integer, boolean) {
    let checked = intops_checked_rem(a, b, width, signed)
    when checked is {
        Option.some(value: v) => { return (v, false) }
        Option.none => {
            let x = intops_normalize(a, width, signed)
            let y = intops_normalize(b, width, signed)
            if y == 0 then { return (x, true) }
            return (0, true)
        }
    }
}

function intops_overflowing_pow(base: integer, exponent: integer, width: integer, signed: boolean) -> (integer, boolean) {
    let checked = intops_checked_pow(base, exponent, width, signed)
    let wrapped = intops_wrapping_pow(base, exponent, width, signed)
    when checked is {
        Option.some(value: v) => { return (v, false) }
        Option.none => { return (wrapped, true) }
    }
}

function intops_overflowing_shl(a: integer, shift: integer, width: integer, signed: boolean) -> (integer, boolean) {
    let checked = intops_checked_shl(a, shift, width, signed)
    let wrapped = intops_wrapping_shl(a, shift, width, signed)
    when checked is {
        Option.some(value: v) => {
            let normalized = intops_normalize(a, width, signed)
            let lost = shift > 0 and ((normalized >> (width - shift)) != 0)
            return (v, lost)
        }
        Option.none => { return (wrapped, true) }
    }
}

function intops_overflowing_shr(a: integer, shift: integer, width: integer, signed: boolean) -> (integer, boolean) {
    let checked = intops_checked_shr(a, shift, width, signed)
    let wrapped = intops_wrapping_shr(a, shift, width, signed)
    when checked is {
        Option.some(value: v) => { return (v, false) }
        Option.none => { return (wrapped, true) }
    }
}

function intops_strict_add(a: integer, b: integer, width: integer, signed: boolean) -> integer {
    let result = intops_checked_add(a, b, width, signed)
    when result is {
        Option.some(value: v) => { return v }
        Option.none => { _runtime_fail("intops.strict_add: overflow"); return 0 }
    }
}

function intops_strict_sub(a: integer, b: integer, width: integer, signed: boolean) -> integer {
    let result = intops_checked_sub(a, b, width, signed)
    when result is {
        Option.some(value: v) => { return v }
        Option.none => { _runtime_fail("intops.strict_sub: overflow"); return 0 }
    }
}

function intops_strict_mul(a: integer, b: integer, width: integer, signed: boolean) -> integer {
    let result = intops_checked_mul(a, b, width, signed)
    when result is {
        Option.some(value: v) => { return v }
        Option.none => { _runtime_fail("intops.strict_mul: overflow"); return 0 }
    }
}

function intops_strict_neg(a: integer, width: integer, signed: boolean) -> integer {
    let result = intops_checked_neg(a, width, signed)
    when result is {
        Option.some(value: v) => { return v }
        Option.none => { _runtime_fail("intops.strict_neg: overflow"); return 0 }
    }
}

function intops_strict_abs(a: integer, width: integer, signed: boolean) -> integer {
    let result = intops_checked_abs(a, width, signed)
    when result is {
        Option.some(value: v) => { return v }
        Option.none => { _runtime_fail("intops.strict_abs: overflow"); return 0 }
    }
}

function intops_strict_div(a: integer, b: integer, width: integer, signed: boolean) -> integer {
    let result = intops_checked_div(a, b, width, signed)
    when result is {
        Option.some(value: v) => { return v }
        Option.none => { _runtime_fail("intops.strict_div: division error"); return 0 }
    }
}

function intops_strict_rem(a: integer, b: integer, width: integer, signed: boolean) -> integer {
    let result = intops_checked_rem(a, b, width, signed)
    when result is {
        Option.some(value: v) => { return v }
        Option.none => { _runtime_fail("intops.strict_rem: division error"); return 0 }
    }
}

function intops_strict_pow(base: integer, exponent: integer, width: integer, signed: boolean) -> integer {
    let result = intops_checked_pow(base, exponent, width, signed)
    when result is {
        Option.some(value: v) => { return v }
        Option.none => { _runtime_fail("intops.strict_pow: overflow"); return 0 }
    }
}

function intops_strict_shl(a: integer, shift: integer, width: integer, signed: boolean) -> integer {
    let result = intops_checked_shl(a, shift, width, signed)
    when result is {
        Option.some(value: v) => { return v }
        Option.none => { _runtime_fail("intops.strict_shl: shift out of range"); return 0 }
    }
}

function intops_strict_shr(a: integer, shift: integer, width: integer, signed: boolean) -> integer {
    let result = intops_checked_shr(a, shift, width, signed)
    when result is {
        Option.some(value: v) => { return v }
        Option.none => { _runtime_fail("intops.strict_shr: shift out of range"); return 0 }
    }
}

function intops_shift_logical(value: integer, shift: integer) -> integer {
    if shift <= 0 then { return value }
    if shift >= 64 then { return 0 }
    let filler = 1 << (64 - shift)
    let unsigned = (value >> shift) & (filler - 1)
    return unsigned
}

function intops_abs(a: integer, width: integer, signed: boolean) -> integer {
    let x = intops_normalize(a, width, signed)
    if not signed then { return x }
    if x < 0 then { return intops_normalize(-x, width, signed) }
    return x
}

function intops_unsigned_abs(a: integer, width: integer, signed: boolean) -> integer {
    if not signed then { return intops_normalize(a, width, false) }
    let x = intops_normalize(a, width, true)
    if x >= 0 then { return x }
    if width >= 64 then { return math.wrapping_negate(x) }
    return intops_normalize(-x, width, false)
}

function intops_signum(a: integer, width: integer, signed: boolean) -> integer {
    let x = intops_normalize(a, width, signed)
    if x > 0 then { return 1 }
    if x < 0 then { return -1 }
    return 0
}

function intops_is_positive(a: integer, width: integer, signed: boolean) -> boolean {
    return intops_normalize(a, width, signed) > 0
}

function intops_is_negative(a: integer, width: integer, signed: boolean) -> boolean {
    return intops_normalize(a, width, signed) < 0
}

function intops_abs_diff(a: integer, b: integer, width: integer, signed: boolean) -> integer {
    let x = intops_normalize(a, width, signed)
    let y = intops_normalize(b, width, signed)
    if x >= y then { return intops_wrapping_sub(x, y, width, false) }
    return intops_wrapping_sub(y, x, width, false)
}

function intops_midpoint(a: integer, b: integer, width: integer, signed: boolean) -> integer {
    let x = intops_normalize(a, width, signed)
    let y = intops_normalize(b, width, signed)
    let result = (x & y) + ((x ^ y) >> 1)
    return intops_normalize(result, width, signed)
}

function intops_clamp_magnitude(a: integer, magnitude: integer, width: integer, signed: boolean) -> integer {
    let x = intops_normalize(a, width, signed)
    if not signed then {
        if x > magnitude then { return magnitude }
        return x
    }
    if x > magnitude then { return magnitude }
    if x < -magnitude then { return -magnitude }
    return x
}

function intops_highest_one(value: integer) -> integer {
    let v = value & limits.INTEGER_MAX
    if v <= 0 then { return 0 }
    let mutable result = 0
    let mutable current = v
    while current > 0 {
        result = current
        current = current & (current - 1)
    }
    return result
}

function intops_lowest_one(value: integer) -> integer {
    if value == 0 then { return 0 }
    return value & math.wrapping_negate(value)
}

function intops_isolate_highest_one(value: integer) -> integer {
    return intops_highest_one(value)
}

function intops_isolate_lowest_one(value: integer) -> integer {
    return intops_lowest_one(value)
}

function intops_carrying_add(a: integer, b: integer, carry: integer, width: integer, signed: boolean) -> (integer, integer) {
    let x = intops_normalize(a, width, signed)
    let y = intops_normalize(b, width, signed)
    let c = carry & 1
    if width >= 64 and not signed then {
        let (partial, carry1) = bits.add(x, y)
        let (result, carry2) = bits.add(partial, c)
        let total_carry = carry1 + carry2
        if total_carry > 1 then { return (result, 1) }
        return (result, total_carry)
    }
    let sum = x + y + c
    let result = intops_normalize(sum, width, signed)
    if not signed then {
        if sum > intops_max_value(width, false) then { return (result, 1) }
        return (result, 0)
    }
    if sum > intops_max_value(width, true) or sum < intops_min_value(width, true) then {
        return (result, 1)
    }
    return (result, 0)
}

function intops_borrowing_sub(a: integer, b: integer, borrow: integer, width: integer, signed: boolean) -> (integer, integer) {
    let x = intops_normalize(a, width, signed)
    let y = intops_normalize(b, width, signed)
    let br = borrow & 1
    if width >= 64 and not signed then {
        let (partial, borrow1) = bits.sub(x, y)
        let (result, borrow2) = bits.sub(partial, br)
        let total_borrow = borrow1 + borrow2
        if total_borrow > 1 then { return (result, 1) }
        return (result, total_borrow)
    }
    let diff = x - y - br
    let result = intops_normalize(diff, width, signed)
    if not signed then {
        if diff < 0 then { return (result, 1) }
        return (result, 0)
    }
    if diff < intops_min_value(width, true) then { return (result, 1) }
    return (result, 0)
}

function intops_carrying_mul(a: integer, b: integer, carry: integer, width: integer, signed: boolean) -> (integer, integer) {
    let x = intops_normalize(a, width, signed)
    let y = intops_normalize(b, width, signed)
    let c = intops_normalize(carry, width, signed)
    if width >= 64 and not signed then {
        let (low, high) = bits.mul(x, y)
        let (result, c1) = bits.add(low, c)
        let extra = high + c1
        if extra > 0 then { return (result, 1) }
        return (result, 0)
    }
    let product = math.checked_mul(x, y)
    when product is {
        Option.some(value: p) => {
            let total = math.checked_add(p, c)
            when total is {
                Option.some(value: t) => {
                    let result = intops_normalize(t, width, signed)
                    if not signed then {
                        if t > intops_max_value(width, false) then { return (result, 1) }
                        return (result, 0)
                    }
                    if t > intops_max_value(width, true) or t < intops_min_value(width, true) then {
                        return (result, 1)
                    }
                    return (result, 0)
                }
                Option.none => { return (intops_normalize(p, width, signed), 1) }
            }
        }
        Option.none => { return (intops_normalize(c, width, signed), 1) }
    }
}

function intops_carryless_mul(a: integer, b: integer, width: integer) -> integer {
    let x = a & intops_bits_mask(width)
    let y = b & intops_bits_mask(width)
    let mutable result = 0
    let mutable index = 0
    while index < width {
        if ((y >> index) & 1) == 1 then {
            result = result ^ (x << index)
        }
        index += 1
    }
    return result & intops_bits_mask(width)
}

function intops_widening_mul(a: integer, b: integer, width: integer, signed: boolean) -> (integer, integer) {
    if width >= 64 then {
        return bits.mul(a, b)
    }
    let x = intops_normalize(a, width, signed)
    let y = intops_normalize(b, width, signed)
    if width == 32 then {
        return bits.mul32(x, y)
    }
    let product = x * y
    let mask = intops_bits_mask(width)
    let low = product & mask
    let high = (product >> width) & mask
    return (low, high)
}

function intops_cast_signed(a: integer, width: integer) -> integer {
    return intops_normalize(a, width, true)
}

function intops_cast_unsigned(a: integer, width: integer) -> integer {
    return intops_normalize(a, width, false)
}

function intops_truncate(a: integer, width: integer, signed: boolean) -> integer {
    return intops_normalize(a, width, signed)
}

function intops_widen(a: integer, width: integer) -> integer {
    return intops_normalize(a, width, false)
}

function intops_checked_cast(a: integer, width: integer, signed: boolean) -> Option<integer> {
    if intops_fits(a, width, signed) then {
        return Option.some(value: a)
    }
    return Option.none
}

function intops_saturating_cast(a: integer, width: integer, signed: boolean) -> integer {
    let low = intops_min_value(width, signed)
    let high = intops_max_value(width, signed)
    if a < low then { return low }
    if a > high then { return high }
    return a
}

function intops_strict_cast(a: integer, width: integer, signed: boolean) -> integer {
    let result = intops_checked_cast(a, width, signed)
    when result is {
        Option.some(value: v) => { return v }
        Option.none => { _runtime_fail("intops.strict_cast: value out of range"); return 0 }
    }
}

function intops_unchecked_cast(a: integer, width: integer, signed: boolean) -> integer {
    return intops_normalize(a, width, signed)
}

function intops_wrapping_cast(a: integer, width: integer, signed: boolean) -> integer {
    return intops_normalize(a, width, signed)
}

function intops_checked_truncate(a: integer, width: integer, signed: boolean) -> Option<integer> {
    return intops_checked_cast(a, width, signed)
}

function intops_saturating_truncate(a: integer, width: integer, signed: boolean) -> integer {
    return intops_saturating_cast(a, width, signed)
}

function intops_strict_truncate(a: integer, width: integer, signed: boolean) -> integer {
    return intops_strict_cast(a, width, signed)
}

function intops_checked_next_power_of_two(a: integer, width: integer, signed: boolean) -> Option<integer> {
    let x = intops_normalize(a, width, signed)
    if signed and x <= 0 then {
        if x == 0 then { return Option.some(value: intops_normalize(1, width, true)) }
        return Option.none
    }
    if x == 0 then { return Option.some(value: 1) }
    let mutable result = 1
    let mutable guard = 0
    while result < x and guard < 65 {
        let doubled = intops_checked_mul(result, 2, width, signed)
        when doubled is {
            Option.none => { return Option.none }
            Option.some(value: v) => { result = v }
        }
        guard += 1
    }
    if result < x then { return Option.none }
    if not signed then {
        if result > intops_max_value(width, false) then { return Option.none }
    }
    return Option.some(value: result)
}

function intops_checked_signed_diff(a: integer, b: integer, width: integer, signed: boolean) -> Option<integer> {
    let x = intops_normalize(a, width, signed)
    let y = intops_normalize(b, width, signed)
    let diff = math.checked_sub(x, y)
    when diff is {
        Option.none => { return Option.none }
        Option.some(value: v) => {
            if width < 64 then {
                let signed_max = (1 << (width - 1)) - 1
                let signed_min = -(1 << (width - 1))
                if v < signed_min or v > signed_max then {
                    return Option.none
                }
            }
            return Option.some(value: v)
        }
    }
}

function intops_div_euclid(a: integer, b: integer, width: integer, signed: boolean) -> integer {
    let x = intops_normalize(a, width, signed)
    let y = intops_normalize(b, width, signed)
    let q = intops_wrapping_div(x, y, width, signed)
    let r = intops_wrapping_rem(x, y, width, signed)
    if r < 0 then {
        if y > 0 then { return intops_wrapping_sub(q, 1, width, signed) }
        return intops_wrapping_add(q, 1, width, signed)
    }
    return q
}

function intops_rem_euclid(a: integer, b: integer, width: integer, signed: boolean) -> integer {
    let x = intops_normalize(a, width, signed)
    let y = intops_normalize(b, width, signed)
    let r = intops_wrapping_rem(x, y, width, signed)
    if r < 0 then {
        if y > 0 then { return r + y }
        return r - y
    }
    return r
}

function intops_checked_div_euclid(a: integer, b: integer, width: integer, signed: boolean) -> Option<integer> {
    let checked = intops_checked_div(a, b, width, signed)
    when checked is {
        Option.none => { return Option.none }
        Option.some(value: v) => { return Option.some(value: intops_div_euclid(a, b, width, signed)) }
    }
}

function intops_checked_rem_euclid(a: integer, b: integer, width: integer, signed: boolean) -> Option<integer> {
    let checked = intops_checked_rem(a, b, width, signed)
    when checked is {
        Option.none => { return Option.none }
        Option.some(value: v) => { return Option.some(value: intops_rem_euclid(a, b, width, signed)) }
    }
}

function intops_overflowing_div_euclid(a: integer, b: integer, width: integer, signed: boolean) -> (integer, boolean) {
    let checked = intops_checked_div_euclid(a, b, width, signed)
    when checked is {
        Option.some(value: v) => { return (v, false) }
        Option.none => {
            let base = intops_overflowing_div(a, b, width, signed)
            let (wrapped, flag) = base
            return (wrapped, true)
        }
    }
}

function intops_overflowing_rem_euclid(a: integer, b: integer, width: integer, signed: boolean) -> (integer, boolean) {
    let checked = intops_checked_rem_euclid(a, b, width, signed)
    when checked is {
        Option.some(value: v) => { return (v, false) }
        Option.none => { return (0, true) }
    }
}

function intops_wrapping_div_euclid(a: integer, b: integer, width: integer, signed: boolean) -> integer {
    return intops_div_euclid(a, b, width, signed)
}

function intops_wrapping_rem_euclid(a: integer, b: integer, width: integer, signed: boolean) -> integer {
    return intops_rem_euclid(a, b, width, signed)
}

function intops_strict_div_euclid(a: integer, b: integer, width: integer, signed: boolean) -> integer {
    let result = intops_checked_div_euclid(a, b, width, signed)
    when result is {
        Option.some(value: v) => { return v }
        Option.none => { _runtime_fail("intops.strict_div_euclid: division error"); return 0 }
    }
}

function intops_strict_rem_euclid(a: integer, b: integer, width: integer, signed: boolean) -> integer {
    let result = intops_checked_rem_euclid(a, b, width, signed)
    when result is {
        Option.some(value: v) => { return v }
        Option.none => { _runtime_fail("intops.strict_rem_euclid: division error"); return 0 }
    }
}

function intops_div_floor(a: integer, b: integer, width: integer, signed: boolean) -> integer {
    let x = intops_normalize(a, width, signed)
    let y = intops_normalize(b, width, signed)
    let q = intops_wrapping_div(x, y, width, signed)
    let r = intops_wrapping_rem(x, y, width, signed)
    if r != 0 and ((r < 0) != (y < 0)) then {
        return intops_wrapping_sub(q, 1, width, signed)
    }
    return q
}

function intops_div_ceil(a: integer, b: integer, width: integer, signed: boolean) -> integer {
    let x = intops_normalize(a, width, signed)
    let y = intops_normalize(b, width, signed)
    let q = intops_wrapping_div(x, y, width, signed)
    let r = intops_wrapping_rem(x, y, width, signed)
    if r != 0 and ((r > 0) == (y > 0)) then {
        return intops_wrapping_add(q, 1, width, signed)
    }
    return q
}

function intops_div_exact(a: integer, b: integer, width: integer, signed: boolean) -> integer {
    let x = intops_normalize(a, width, signed)
    let y = intops_normalize(b, width, signed)
    if y == 0 then { _runtime_fail("intops.div_exact: division by zero") }
    let r = intops_wrapping_rem(x, y, width, signed)
    if r != 0 then { _runtime_fail("intops.div_exact: not exactly divisible") }
    return intops_wrapping_div(x, y, width, signed)
}

function intops_checked_div_exact(a: integer, b: integer, width: integer, signed: boolean) -> Option<integer> {
    let x = intops_normalize(a, width, signed)
    let y = intops_normalize(b, width, signed)
    if y == 0 then { return Option.none }
    let r = intops_wrapping_rem(x, y, width, signed)
    if r != 0 then { return Option.none }
    return intops_checked_div(x, y, width, signed)
}

function intops_unchecked_div_exact(a: integer, b: integer, width: integer, signed: boolean) -> integer {
    return intops_div_exact(a, b, width, signed)
}

function intops_isqrt(a: integer, width: integer, signed: boolean) -> integer {
    let x = intops_normalize(a, width, signed)
    if x <= 0 then { return 0 }
    if width < 64 and x < 2147483648 then {
        return math.isqrt(x)
    }
    if x < 2147483648 then { return math.isqrt(x) }
    let mutable low = 0
    let mutable high = x
    let mutable result = 0
    while low <= high {
        let mid = low + (high - low) / 2
        if mid != 0 and mid <= x / mid then {
            result = mid
            low = mid + 1
        } else {
            high = mid - 1
        }
    }
    return result
}

function intops_checked_isqrt(a: integer, width: integer, signed: boolean) -> Option<integer> {
    let x = intops_normalize(a, width, signed)
    if x < 0 then { return Option.none }
    return Option.some(value: intops_isqrt(x, width, signed))
}

function intops_from_str_radix(text: string, radix: integer, width: integer, signed: boolean) -> Option<integer> {
    if radix < 2 or radix > 36 then { return Option.none }
    let parsed = parse.integer(text, radix)
    when parsed is {
        Result.ok(value: value) => {
            if not intops_fits(value, width, signed) then {
                if signed then { return Option.none }
            }
            if not signed and value < 0 then { return Option.none }
            return Option.some(value: intops_normalize(value, width, signed))
        }
        Result.error(problem: e) => { return Option.none }
    }
}

function intops_from_ascii_bytes(data: Bytes, width: integer, signed: boolean) -> Option<integer> {
    let text = bytes.to_string(data)
    when text is {
        Result.ok(value: value) => {
            return intops_from_str_radix(value, 10, width, signed)
        }
        Result.error(problem: e) => { return Option.none }
    }
}

function intops_from_ascii_bytes_radix(data: Bytes, radix: integer, width: integer, signed: boolean) -> Option<integer> {
    let text = bytes.to_string(data)
    when text is {
        Result.ok(value: value) => {
            return intops_from_str_radix(value, radix, width, signed)
        }
        Result.error(problem: e) => { return Option.none }
    }
}

function intops_endian_swap(a: integer, width: integer, signed: boolean) -> integer {
    let x = intops_normalize(a, width, signed)
    if width == 16 then { return intops_normalize(bits.swap_bytes_u16(x), width, signed) }
    if width == 32 then { return intops_normalize(bits.swap_bytes_u32(x), width, signed) }
    if width == 64 then { return bits.swap_bytes_u64(x) }
    return x
}

function intops_from_be(a: integer, width: integer, signed: boolean) -> integer {
    return intops_endian_swap(a, width, signed)
}

function intops_from_le(a: integer, width: integer, signed: boolean) -> integer {
    return intops_endian_swap(a, width, signed)
}

function intops_to_be(a: integer, width: integer, signed: boolean) -> integer {
    return intops_endian_swap(a, width, signed)
}

function intops_to_le(a: integer, width: integer, signed: boolean) -> integer {
    return intops_endian_swap(a, width, signed)
}

function intops_funnel_shl(a: integer, b: integer, shift: integer, width: integer) -> integer {
    let count = shift % width
    if count == 0 then { return a }
    return intops_normalize((a << count) | (b >> (width - count)), width, false)
}

function intops_funnel_shr(a: integer, b: integer, shift: integer, width: integer) -> integer {
    let count = shift % width
    if count == 0 then { return b }
    return intops_normalize((a << (width - count)) | (b >> count), width, false)
}

function intops_unbounded_shl(a: integer, shift: integer, width: integer, signed: boolean) -> integer {
    if shift >= width then { return 0 }
    let x = intops_normalize(a, width, signed)
    return intops_normalize(x << shift, width, signed)
}

function intops_unbounded_shr(a: integer, shift: integer, width: integer, signed: boolean) -> integer {
    let x = intops_normalize(a, width, signed)
    if shift >= width then {
        if signed and x < 0 then { return -1 }
        return 0
    }
    return intops_normalize(x >> shift, width, signed)
}

function intops_shl_exact(a: integer, shift: integer, width: integer, signed: boolean) -> (integer, boolean) {
    return intops_overflowing_shl(a, shift, width, signed)
}

function intops_shr_exact(a: integer, shift: integer, width: integer, signed: boolean) -> (integer, boolean) {
    if shift < 0 or shift >= width then { return (0, true) }
    let x = intops_normalize(a, width, signed)
    if not signed and width >= 64 then {
        if shift == 0 then { return (x, false) }
        return (intops_shift_logical(x, shift), false)
    }
    return (intops_normalize(x >> shift, width, signed), false)
}

function intops_extract_bits(a: integer, start: integer, end: integer, width: integer) -> integer {
    if end <= start or start < 0 or end > width then { return 0 }
    let span = end - start
    let x = intops_normalize(a, width, false)
    return (x >> start) & intops_bits_mask(span)
}

function intops_deposit_bits(a: integer, value: integer, start: integer, end: integer, width: integer, signed: boolean) -> integer {
    if end <= start or start < 0 or end > width then { return intops_normalize(a, width, signed) }
    let span = end - start
    let mask = intops_bits_mask(span) << start
    let x = intops_normalize(a, width, false)
    let cleaned = x & (intops_bits_mask(width) ^ mask)
    let inserted = (value & intops_bits_mask(span)) << start
    return intops_normalize(cleaned | inserted, width, signed)
}

function intops_unchecked_add(a: integer, b: integer, width: integer, signed: boolean) -> integer {
    return intops_wrapping_add(a, b, width, signed)
}

function intops_unchecked_sub(a: integer, b: integer, width: integer, signed: boolean) -> integer {
    return intops_wrapping_sub(a, b, width, signed)
}

function intops_unchecked_mul(a: integer, b: integer, width: integer, signed: boolean) -> integer {
    return intops_wrapping_mul(a, b, width, signed)
}

function intops_unchecked_neg(a: integer, width: integer, signed: boolean) -> integer {
    return intops_wrapping_neg(a, width, signed)
}

function intops_unchecked_shl(a: integer, shift: integer, width: integer, signed: boolean) -> integer {
    let result = intops_checked_shl(a, shift % width, width, signed)
    when result is {
        Option.some(value: v) => { return v }
        Option.none => { return 0 }
    }
}

function intops_unchecked_shr(a: integer, shift: integer, width: integer, signed: boolean) -> integer {
    let result = intops_checked_shr(a, shift % width, width, signed)
    when result is {
        Option.some(value: v) => { return v }
        Option.none => { return 0 }
    }
}

function intops_unchecked_shl_exact(a: integer, shift: integer, width: integer, signed: boolean) -> (integer, boolean) {
    return intops_shl_exact(a, shift, width, signed)
}

function intops_unchecked_shr_exact(a: integer, shift: integer, width: integer, signed: boolean) -> (integer, boolean) {
    return intops_shr_exact(a, shift, width, signed)
}

function intops_unchecked_disjoint_bitor(a: integer, b: integer, width: integer, signed: boolean) -> integer {
    return intops_normalize(a | b, width, signed)
}

function intops_unchecked_div_exact_checked(a: integer, b: integer, width: integer, signed: boolean) -> Option<integer> {
    return intops_checked_div_exact(a, b, width, signed)
}

function intops_unchecked_cast_signed(a: integer, width: integer) -> integer {
    return intops_cast_signed(a, width)
}
