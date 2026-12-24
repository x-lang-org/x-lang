// X standard library compatibility layer: Zig math helpers (module zigmathapi)
//
// Integer utilities, checked arithmetic and approximate comparisons that
// complement X's core math and bigint modules.

module zigmathapi

import math
import bigint
import errors
import bytes

function zigmathapi_approx_eq_abs(a: float, b: float, tolerance: float) -> boolean {
    return math_abs(a - b) <= tolerance
}

function zigmathapi_approx_eq_rel(a: float, b: float, tolerance: float) -> boolean {
    let diff = math_abs(a - b)
    let norm = math_max(math_abs(a), math_abs(b))
    if norm == 0.0 then { return true }
    return diff <= tolerance * norm
}

function zigmathapi_gcd(a: integer, b: integer) -> integer {
    let mutable x = math_abs(a)
    let mutable y = math_abs(b)
    while y != 0 {
        let t = x % y
        x = y
        y = t
    }
    return x
}

function zigmathapi_lcm(a: integer, b: integer) -> integer {
    if a == 0 or b == 0 then { return 0 }
    return math_abs((a / zigmathapi_gcd(a, b)) * b)
}

function zigmathapi_lerp(a: float, b: float, t: float) -> float {
    return a + (b - a) * t
}

function zigmathapi_div_floor(a: integer, b: integer) -> integer {
    let q = a / b
    let r = a % b
    if r != 0 and ((r < 0) != (b < 0)) then { return q - 1 }
    return q
}

function zigmathapi_div_ceil(a: integer, b: integer) -> integer {
    let q = a / b
    let r = a % b
    if r != 0 and ((r < 0) == (b < 0)) then { return q + 1 }
    return q
}

function zigmathapi_div_trunc(a: integer, b: integer) -> integer {
    return a / b
}

function zigmathapi_div_exact(a: integer, b: integer) -> Result<integer, Error> {
    if b == 0 then {
        return Result.error(problem: errors.new(kind: ErrorKind.invalid_input, message: "division by zero"))
    }
    if a % b != 0 then {
        return Result.error(problem: errors.new(kind: ErrorKind.invalid_input, message: "inexact division"))
    }
    return Result.ok(value: a / b)
}

function zigmathapi_is_power_of_two(value: integer) -> boolean {
    if value <= 0 then { return false }
    return (value & (value - 1)) == 0
}

function zigmathapi_ceil_power_of_two(value: integer) -> integer {
    if value <= 1 then { return 1 }
    let mutable p = 1
    while p < value {
        p = p << 1
    }
    return p
}

function zigmathapi_floor_power_of_two(value: integer) -> integer {
    if value <= 1 then { return 1 }
    let mutable p = 1
    while (p << 1) <= value {
        p = p << 1
    }
    return p
}

function zigmathapi_log2_int(value: integer) -> integer {
    if value <= 0 then { return 0 }
    let mutable n = value
    let mutable bits = 0
    while n > 1 {
        n = n >> 1
        bits = bits + 1
    }
    return bits
}

function zigmathapi_log2_int_ceil(value: integer) -> integer {
    let bits = zigmathapi_log2_int(value)
    if (1 << bits) < value then { return bits + 1 }
    return bits
}

function zigmathapi_log_int(value: integer, base: integer) -> integer {
    if base <= 1 or value <= 0 then { return 0 }
    let mutable n = value
    let mutable count = 0
    while n >= base {
        n = n / base
        count = count + 1
    }
    return count
}

function zigmathapi_max_int(bits: integer) -> integer {
    if bits <= 0 then { return 0 }
    if bits >= 63 then { return 9223372036854775807 }
    return (1 << bits) - 1
}

function zigmathapi_min_int(bits: integer) -> integer {
    if bits <= 0 then { return 0 }
    if bits >= 64 then { return -9223372036854775807 - 1 }
    return -(1 << (bits - 1))
}

function zigmathapi_add(a: integer, b: integer) -> Result<integer, Error> {
    if (b > 0 and a > 9223372036854775807 - b) or (b < 0 and a < (-9223372036854775807 - 1) - b) then {
        return Result.error(problem: errors.new(kind: ErrorKind.out_of_range, message: "integer overflow"))
    }
    return Result.ok(value: a + b)
}

function zigmathapi_sub(a: integer, b: integer) -> Result<integer, Error> {
    if (b < 0 and a > 9223372036854775807 + b) or (b > 0 and a < (-9223372036854775807 - 1) + b) then {
        return Result.error(problem: errors.new(kind: ErrorKind.out_of_range, message: "integer overflow"))
    }
    return Result.ok(value: a - b)
}

function zigmathapi_mul(a: integer, b: integer) -> Result<integer, Error> {
    if a == 0 or b == 0 then { return Result.ok(value: 0) }
    let limit = 9223372036854775807
    if a > 0 and b > 0 and a > limit / b then {
        return Result.error(problem: errors.new(kind: ErrorKind.out_of_range, message: "integer overflow"))
    }
    if a < 0 and b < 0 and a < limit / b then {
        return Result.error(problem: errors.new(kind: ErrorKind.out_of_range, message: "integer overflow"))
    }
    if a < 0 and b > 0 and a < (-limit - 1) / b then {
        return Result.error(problem: errors.new(kind: ErrorKind.out_of_range, message: "integer overflow"))
    }
    if a > 0 and b < 0 and b < (-limit - 1) / a then {
        return Result.error(problem: errors.new(kind: ErrorKind.out_of_range, message: "integer overflow"))
    }
    return Result.ok(value: a * b)
}

function zigmathapi_negate(a: integer) -> Result<integer, Error> {
    if a == -9223372036854775807 - 1 then {
        return Result.error(problem: errors.new(kind: ErrorKind.out_of_range, message: "integer overflow"))
    }
    return Result.ok(value: -a)
}

function zigmathapi_rem(a: integer, b: integer) -> integer {
    return a % b
}

function zigmathapi_shl(a: integer, shift: integer) -> integer {
    if shift < 0 then { return a >> (0 - shift) }
    return a << shift
}

function zigmathapi_shr(a: integer, shift: integer) -> integer {
    if shift < 0 then { return a << (0 - shift) }
    return a >> shift
}

function zigmathapi_rotl(a: integer, shift: integer) -> integer {
    let s = shift & 63
    if s == 0 then { return a }
    return (a << s) | ((a >> (64 - s)) & ((1 << s) - 1))
}

function zigmathapi_rotr(a: integer, shift: integer) -> integer {
    let s = shift & 63
    if s == 0 then { return a }
    return (a >> s) | (a << (64 - s))
}

function zigmathapi_signbit(value: float) -> boolean {
    return math_signbit(value)
}

function zigmathapi_f80_from_float(value: float) -> float {
    return value
}

function zigmathapi_f80_to_float(value: float) -> float {
    return value
}

function zigmathapi_raise_div_by_zero() -> unit {
    _runtime_fail("division by zero")
}

function zigmathapi_raise_inexact() -> unit {
    _runtime_fail("inexact result")
}

function zigmathapi_raise_invalid() -> unit {
    _runtime_fail("invalid operation")
}

function zigmathapi_raise_overflow() -> unit {
    _runtime_fail("integer overflow")
}

function zigmathapi_raise_underflow() -> unit {
    _runtime_fail("floating point underflow")
}

function zigmathapi_big_div_floor(a: BigInt, b: BigInt) -> BigInt {
    let dm = bigint_divmod(a, b)
    if bigint_is_zero(dm.remainder) then { return dm.quotient }
    if bigint_is_negative(a) != bigint_is_negative(b) then {
        return bigint_sub(dm.quotient, bigint_from_integer(1))
    }
    return dm.quotient
}

function zigmathapi_big_div_ceil(a: BigInt, b: BigInt) -> BigInt {
    let dm = bigint_divmod(a, b)
    if bigint_is_zero(dm.remainder) then { return dm.quotient }
    if bigint_is_negative(a) == bigint_is_negative(b) then {
        return bigint_add(dm.quotient, bigint_from_integer(1))
    }
    return dm.quotient
}

function zigmathapi_big_pop_count(value: BigInt) -> integer {
    let magnitude = bigint_abs(value)
    let length = bigint_bit_length(magnitude)
    let mutable ones = 0
    let mutable i = 0
    while i < length {
        if bigint_bit(magnitude, i) != 0 then { ones = ones + 1 }
        i = i + 1
    }
    return ones
}

function zigmathapi_degrees_to_radians(degrees: float) -> float {
    return degrees * 0.017453292519943295
}

function zigmathapi_radians_to_degrees(radians: float) -> float {
    return radians * 57.29577951308232
}

function zigmathapi_order(a: float, b: float) -> integer {
    if a < b then { return -1 }
    if a > b then { return 1 }
    return 0
}

function zigmathapi_order_compare(a: float, b: float) -> integer {
    return zigmathapi_order(a, b)
}

function zigmathapi_order_differ(a: float, b: float) -> boolean {
    return zigmathapi_order(a, b) != 0
}

function zigmathapi_order_invert(order: integer) -> integer {
    return 0 - order
}

function zigmathapi_sign(value: float) -> integer {
    if value > 0.0 then { return 1 }
    if value < 0.0 then { return -1 }
    return 0
}

function zigmathapi_compare(a: float, b: float) -> string {
    if a < b then { return "lt" }
    if a > b then { return "gt" }
    return "eq"
}

function zigmathapi_complex_mulbyi(real: float, imag: float) -> (float, float) {
    return (0.0 - imag, real)
}

function zigmathapi_bool_mask(flag: boolean) -> integer {
    if flag then { return -1 }
    return 0
}

function zigmathapi_sign_extend(value: integer, bits: integer) -> integer {
    if bits <= 0 or bits >= 64 then { return value }
    let mask = (1 << bits) - 1
    let narrowed = value & mask
    let sign_bit = 1 << (bits - 1)
    if (narrowed & sign_bit) != 0 then {
        return narrowed - (1 << bits)
    }
    return narrowed
}

function zigmathapi_calc_limb_len(bits: integer) -> integer {
    if bits <= 0 then { return 1 }
    return (bits + 63) / 64
}

function zigmathapi_big_bit_and(a: BigInt, b: BigInt) -> BigInt {
    let a_bytes = bigint_bytes(bigint_abs(a))
    let b_bytes = bigint_bytes(bigint_abs(b))
    let length = a_bytes.length()
    let mutable length2 = b_bytes.length()
    if length2 > length then { length2 = length }
    let out = bytes.new(length2)
    let mutable i = 0
    while i < length2 {
        let av = bigint_byte_at(a_bytes, i)
        let bv = bigint_byte_at(b_bytes, i)
        bytes.append(out, av & bv)
        i = i + 1
    }
    let result = bigint_set_bytes(out)
    if bigint_is_negative(a) and bigint_is_negative(b) then { return bigint_negate(result) }
    return result
}

function bigint_byte_at(data: Bytes, index: integer) -> integer {
    let item = bytes_get(data, index)
    when item is {
        Option.some(value: v) => { return v }
        Option.none => { return 0 }
    }
    return 0
}

function zigmathapi_big_bit_or(a: BigInt, b: BigInt) -> BigInt {
    let a_bytes = bigint_bytes(bigint_abs(a))
    let b_bytes = bigint_bytes(bigint_abs(b))
    let mutable length = a_bytes.length()
    if b_bytes.length() > length then { length = b_bytes.length() }
    let out = bytes.new(length)
    let mutable i = 0
    while i < length {
        let av = bigint_byte_at(a_bytes, i)
        let bv = bigint_byte_at(b_bytes, i)
        bytes.append(out, av | bv)
        i = i + 1
    }
    let result = bigint_set_bytes(out)
    if bigint_is_negative(a) or bigint_is_negative(b) then { return bigint_negate(result) }
    return result
}

function zigmathapi_big_bit_xor(a: BigInt, b: BigInt) -> BigInt {
    let a_bytes = bigint_bytes(bigint_abs(a))
    let b_bytes = bigint_bytes(bigint_abs(b))
    let mutable length = a_bytes.length()
    if b_bytes.length() > length then { length = b_bytes.length() }
    let out = bytes.new(length)
    let mutable i = 0
    while i < length {
        let av = bigint_byte_at(a_bytes, i)
        let bv = bigint_byte_at(b_bytes, i)
        bytes.append(out, av ^ bv)
        i = i + 1
    }
    let result = bigint_set_bytes(out)
    if bigint_is_negative(a) != bigint_is_negative(b) then { return bigint_negate(result) }
    return result
}

function zigmathapi_big_clz(value: BigInt) -> integer {
    if bigint_is_zero(value) then { return 64 }
    let length = bigint_bit_length(value)
    let remainder = length % 64
    if remainder == 0 then { return 0 }
    return 64 - remainder
}

function zigmathapi_big_bit_count_twos_comp(value: BigInt, signed: boolean) -> integer {
    let magnitude_bits = bigint_bit_length(value)
    if bigint_is_zero(value) then {
        if signed then { return 1 }
        return 0
    }
    if signed then { return magnitude_bits + 1 }
    if bigint_is_negative(value) then { return magnitude_bits + 2 }
    return magnitude_bits
}

function zigmathapi_big_bit_not_wrap(value: BigInt, bits: integer) -> BigInt {
    if bits <= 0 then { return bigint_from_integer(0) }
    let modulus = bigint_pow(bigint_from_integer(2), bits)
    let inverted = bigint_sub(bigint_negate(value), bigint_from_integer(1))
    return bigint_nonnegative_remainder(inverted, modulus)
}

function zigmathapi_big_bit_reverse(value: BigInt, bits: integer) -> BigInt {
    if bits <= 0 then { return bigint_from_integer(0) }
    let negative = bigint_is_negative(value)
    let magnitude = bigint_abs(value)
    let mutable result = bigint_from_integer(0)
    let mutable i = 0
    while i < bits {
        if bigint_bit(magnitude, i) != 0 then {
            let addend = bigint_pow(bigint_from_integer(2), bits - 1 - i)
            result = bigint_add(result, addend)
        }
        i = i + 1
    }
    if negative then { return bigint_negate(result) }
    return result
}

function zigmathapi_big_byte_swap(value: BigInt, count: integer) -> BigInt {
    let data = bigint_bytes(bigint_abs(value))
    let byte_count = bytes.length(data)
    let mutable total = byte_count
    if count > total then { total = count }
    let pad = total - byte_count
    let out = bytes.new(total)
    let mutable j = total - 1
    while j >= 0 {
        let source = j - pad
        if source >= 0 and source < byte_count then {
            let item = bytes.get(data, source)
            when item is {
                Option.some(value: v) => { bytes.append(out, v) }
                Option.none => { }
            }
        } else {
            bytes.append(out, 0)
        }
        j = j - 1
    }
    let result = bigint_set_bytes(out)
    if bigint_is_negative(value) then { return bigint_negate(result) }
    return result
}
