// X standard library: software 128-bit integers (module int128)
//
// X integers are signed 64-bit values, so Rust's u128/i128 are implemented
// here as four unsigned 32-bit limbs (little-endian limb order: l0 holds
// bits 0..31, l3 holds bits 96..127).  All arithmetic is performed on 16-bit
// halves internally where products would otherwise overflow a 64-bit X
// integer.  Unsigned operations interpret the bit pattern as 0..2^128-1;
// signed operations use two's complement.  Values convert to/from X integers
// via int128_from_u64 / int128_from_i64 / int128_to_u64_raw / int128_to_i64_raw.

module int128

import bits
import bytes
import errors
import limits
import math

constant INT128_BITS = 128
constant INT128_SIGN_BIT = 2147483648
constant INT128_LIMB_MASK = 4294967295
constant INT128_LIMB_BASE = 4294967296

record Int128 {
    l0: integer,
    l1: integer,
    l2: integer,
    l3: integer,
}

function int128_make(l0: integer, l1: integer, l2: integer, l3: integer) -> Int128 {
    return Int128(
        l0: l0 & INT128_LIMB_MASK,
        l1: l1 & INT128_LIMB_MASK,
        l2: l2 & INT128_LIMB_MASK,
        l3: l3 & INT128_LIMB_MASK)
}

function int128_zero() -> Int128 {
    return Int128(l0: 0, l1: 0, l2: 0, l3: 0)
}

function int128_one() -> Int128 {
    return Int128(l0: 1, l1: 0, l2: 0, l3: 0)
}

function int128_max() -> Int128 {
    return Int128(l0: INT128_LIMB_MASK, l1: INT128_LIMB_MASK, l2: INT128_LIMB_MASK, l3: INT128_LIMB_MASK)
}

function int128_min() -> Int128 {
    return Int128(l0: 0, l1: 0, l2: 0, l3: INT128_SIGN_BIT)
}

function int128_max_signed() -> Int128 {
    return Int128(l0: INT128_LIMB_MASK, l1: INT128_LIMB_MASK, l2: INT128_LIMB_MASK, l3: INT128_SIGN_BIT - 1)
}

function int128_from_parts(hi: integer, lo: integer) -> Int128 {
    return Int128(
        l0: lo & INT128_LIMB_MASK,
        l1: (lo >> 32) & INT128_LIMB_MASK,
        l2: hi & INT128_LIMB_MASK,
        l3: (hi >> 32) & INT128_LIMB_MASK)
}

function int128_hi(value: Int128) -> integer {
    return (value.l3 << 32) | value.l2
}

function int128_lo(value: Int128) -> integer {
    return (value.l1 << 32) | value.l0
}

function int128_from_u64(value: integer) -> Int128 {
    return Int128(l0: value & INT128_LIMB_MASK, l1: (value >> 32) & INT128_LIMB_MASK, l2: 0, l3: 0)
}

function int128_from_i64(value: integer) -> Int128 {
    let mutable high = 0
    if value < 0 then {
        high = INT128_LIMB_MASK
    }
    return Int128(l0: value & INT128_LIMB_MASK, l1: (value >> 32) & INT128_LIMB_MASK, l2: high, l3: high)
}

function int128_to_u64_raw(value: Int128) -> integer {
    return (value.l1 << 32) | value.l0
}

function int128_to_i64_raw(value: Int128) -> integer {
    return (value.l1 << 32) | value.l0
}

function int128_is_zero(value: Int128) -> boolean {
    return value.l0 == 0 and value.l1 == 0 and value.l2 == 0 and value.l3 == 0
}

function int128_is_negative(value: Int128) -> boolean {
    return value.l3 >= INT128_SIGN_BIT
}

function int128_is_positive(value: Int128) -> boolean {
    return not int128_is_negative(value) and not int128_is_zero(value)
}

function int128_eq(a: Int128, b: Int128) -> boolean {
    return a.l0 == b.l0 and a.l1 == b.l1 and a.l2 == b.l2 and a.l3 == b.l3
}

function int128_cmp(a: Int128, b: Int128) -> integer {
    if a.l3 != b.l3 then {
        if a.l3 < b.l3 then { return -1 }
        return 1
    }
    if a.l2 != b.l2 then {
        if a.l2 < b.l2 then { return -1 }
        return 1
    }
    if a.l1 != b.l1 then {
        if a.l1 < b.l1 then { return -1 }
        return 1
    }
    if a.l0 != b.l0 then {
        if a.l0 < b.l0 then { return -1 }
        return 1
    }
    return 0
}

function int128_cmp_signed(a: Int128, b: Int128) -> integer {
    let an = int128_is_negative(a)
    let bn = int128_is_negative(b)
    if an != bn then {
        if an then { return -1 }
        return 1
    }
    if an then {
        return 0 - int128_cmp(a, b)
    }
    return int128_cmp(a, b)
}

function int128_neg(a: Int128) -> Int128 {
    return int128_add(int128_not(a), int128_one())
}

function int128_add(a: Int128, b: Int128) -> Int128 {
    let s0 = a.l0 + b.l0
    let c0 = s0 >> 32
    let s1 = a.l1 + b.l1 + c0
    let c1 = s1 >> 32
    let s2 = a.l2 + b.l2 + c1
    let c2 = s2 >> 32
    let s3 = a.l3 + b.l3 + c2
    return Int128(l0: s0 & INT128_LIMB_MASK, l1: s1 & INT128_LIMB_MASK,
                   l2: s2 & INT128_LIMB_MASK, l3: s3 & INT128_LIMB_MASK)
}

function int128_add_carry(a: Int128, b: Int128) -> boolean {
    return int128_cmp(int128_add(a, b), a) < 0
}

function int128_sub(a: Int128, b: Int128) -> Int128 {
    let d0 = a.l0 - b.l0
    let mutable br = 0
    if d0 < 0 then { br = 1 }
    let d1 = a.l1 - b.l1 - br
    br = 0
    if d1 < 0 then { br = 1 }
    let d2 = a.l2 - b.l2 - br
    br = 0
    if d2 < 0 then { br = 1 }
    let d3 = a.l3 - b.l3 - br
    return Int128(l0: d0 & INT128_LIMB_MASK, l1: d1 & INT128_LIMB_MASK,
                   l2: d2 & INT128_LIMB_MASK, l3: d3 & INT128_LIMB_MASK)
}

function int128_sub_borrow(a: Int128, b: Int128) -> boolean {
    return int128_cmp(a, b) < 0
}

function int128_not(a: Int128) -> Int128 {
    return Int128(l0: a.l0 ^ INT128_LIMB_MASK, l1: a.l1 ^ INT128_LIMB_MASK,
                   l2: a.l2 ^ INT128_LIMB_MASK, l3: a.l3 ^ INT128_LIMB_MASK)
}

function int128_and(a: Int128, b: Int128) -> Int128 {
    return Int128(l0: a.l0 & b.l0, l1: a.l1 & b.l1, l2: a.l2 & b.l2, l3: a.l3 & b.l3)
}

function int128_or(a: Int128, b: Int128) -> Int128 {
    return Int128(l0: a.l0 | b.l0, l1: a.l1 | b.l1, l2: a.l2 | b.l2, l3: a.l3 | b.l3)
}

function int128_xor(a: Int128, b: Int128) -> Int128 {
    return Int128(l0: a.l0 ^ b.l0, l1: a.l1 ^ b.l1, l2: a.l2 ^ b.l2, l3: a.l3 ^ b.l3)
}

function int128_u16_limbs(a: Int128) -> [integer] {
    return [
        a.l0 & 65535, (a.l0 >> 16) & 65535,
        a.l1 & 65535, (a.l1 >> 16) & 65535,
        a.l2 & 65535, (a.l2 >> 16) & 65535,
        a.l3 & 65535, (a.l3 >> 16) & 65535,
    ]
}

function int128_from_u16_limbs(limbs: [integer]) -> Int128 {
    return int128_make(
        limbs[0] | (limbs[1] << 16),
        limbs[2] | (limbs[3] << 16),
        limbs[4] | (limbs[5] << 16),
        limbs[6] | (limbs[7] << 16))
}

function int128_mul(a: Int128, b: Int128) -> Int128 {
    let al = int128_u16_limbs(a)
    let bl = int128_u16_limbs(b)
    let mutable acc: [integer] = [0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0]
    let mutable i = 0
    while i < 8 {
        let mutable j = 0
        while j < 8 {
            acc[i + j] = acc[i + j] + al[i] * bl[j]
            j = j + 1
        }
        i = i + 1
    }
    let mutable carry = 0
    let mutable k = 0
    while k < 16 {
        let v = acc[k] + carry
        acc[k] = v & 65535
        carry = v >> 16
        k = k + 1
    }
    let mutable out: [integer] = [0, 0, 0, 0, 0, 0, 0, 0]
    k = 0
    while k < 8 {
        out[k] = acc[k]
        k = k + 1
    }
    return int128_from_u16_limbs(out)
}

function int128_mul_small(a: Int128, factor: integer) -> Int128 {
    let mutable limbs: [integer] = [0, 0, 0, 0, 0, 0, 0, 0]
    let al = int128_u16_limbs(a)
    let f0 = factor & 65535
    let f1 = (factor >> 16) & 65535
    let mutable acc: [integer] = [0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0]
    let mutable i = 0
    while i < 8 {
        acc[i] = acc[i] + al[i] * f0
        acc[i + 1] = acc[i + 1] + al[i] * f1
        i = i + 1
    }
    let mutable carry = 0
    i = 0
    while i < 16 {
        let v = acc[i] + carry
        acc[i] = v & 65535
        carry = v >> 16
        i = i + 1
    }
    i = 0
    while i < 8 {
        limbs[i] = acc[i]
        i = i + 1
    }
    return int128_from_u16_limbs(limbs)
}

function int128_shl(a: Int128, amount: integer) -> Int128 {
    if amount <= 0 then { return a }
    if amount >= 128 then { return int128_zero() }
    let words = amount / 32
    let bits_shift = amount % 32
    let src = [a.l0, a.l1, a.l2, a.l3]
    let mutable out = [0, 0, 0, 0]
    let mutable i = 0
    while i < 4 {
        let si = i - words
        if si >= 0 then {
            let mutable v = src[si] << bits_shift
            if bits_shift > 0 and si - 1 >= 0 then {
                v = v | (src[si - 1] >> (32 - bits_shift))
            }
            out[i] = v & INT128_LIMB_MASK
        }
        i = i + 1
    }
    return int128_make(out[0], out[1], out[2], out[3])
}

function int128_shr(a: Int128, amount: integer) -> Int128 {
    if amount <= 0 then { return a }
    if amount >= 128 then { return int128_zero() }
    let words = amount / 32
    let bits_shift = amount % 32
    let src = [a.l0, a.l1, a.l2, a.l3]
    let mutable out = [0, 0, 0, 0]
    let mutable i = 0
    while i < 4 {
        let si = i + words
        if si < 4 then {
            let mutable v = src[si] >> bits_shift
            if bits_shift > 0 and si + 1 < 4 then {
                v = v | ((src[si + 1] << (32 - bits_shift)) & INT128_LIMB_MASK)
            }
            out[i] = v & INT128_LIMB_MASK
        }
        i = i + 1
    }
    return int128_make(out[0], out[1], out[2], out[3])
}

function int128_shr_signed(a: Int128, amount: integer) -> Int128 {
    if amount <= 0 then { return a }
    if amount >= 128 then {
        if int128_is_negative(a) then { return int128_max() }
        return int128_zero()
    }
    if int128_is_negative(a) then {
        return int128_not(int128_shr(int128_not(a), amount))
    }
    return int128_shr(a, amount)
}

function int128_test_bit(a: Int128, index: integer) -> boolean {
    if index < 0 or index >= 128 then { return false }
    let word = index / 32
    let bit = index % 32
    let mutable limb = a.l0
    if word == 1 then { limb = a.l1 }
    if word == 2 then { limb = a.l2 }
    if word == 3 then { limb = a.l3 }
    return ((limb >> bit) & 1) == 1
}

function int128_set_bit(a: Int128, index: integer) -> Int128 {
    let word = index / 32
    let mask = 1 << (index % 32)
    if word == 0 then { return Int128(l0: a.l0 | mask, l1: a.l1, l2: a.l2, l3: a.l3) }
    if word == 1 then { return Int128(l0: a.l0, l1: a.l1 | mask, l2: a.l2, l3: a.l3) }
    if word == 2 then { return Int128(l0: a.l0, l1: a.l1, l2: a.l2 | mask, l3: a.l3) }
    return Int128(l0: a.l0, l1: a.l1, l2: a.l2, l3: a.l3 | mask)
}

function int128_divrem(a: Int128, b: Int128) -> (Int128, Int128) {
    if int128_is_zero(b) then {
        _runtime_fail("int128: division by zero")
    }
    let mutable q = int128_zero()
    let mutable r = int128_zero()
    let mutable i = 127
    while i >= 0 {
        r = int128_shl(r, 1)
        let l0 = r.l0
        if int128_test_bit(a, i) then {
            r = Int128(l0: l0 | 1, l1: r.l1, l2: r.l2, l3: r.l3)
        }
        if int128_cmp(r, b) >= 0 then {
            r = int128_sub(r, b)
            q = int128_set_bit(q, i)
        }
        i = i - 1
    }
    return (q, r)
}

function int128_div(a: Int128, b: Int128) -> Int128 {
    let (q, r) = int128_divrem(a, b)
    return q
}

function int128_rem(a: Int128, b: Int128) -> Int128 {
    let (q, r) = int128_divrem(a, b)
    return r
}

function int128_divrem_small(a: Int128, divisor: integer) -> (Int128, integer) {
    if divisor <= 0 then {
        _runtime_fail("int128: small division by non-positive value")
    }
    let limbs = [a.l3, a.l2, a.l1, a.l0]
    let mutable qlimbs = [0, 0, 0, 0]
    let mutable rem = 0
    let mutable i = 0
    while i < 4 {
        let cur = rem * INT128_LIMB_BASE + limbs[i]
        qlimbs[i] = cur / divisor
        rem = cur % divisor
        i = i + 1
    }
    let q = int128_make(qlimbs[3], qlimbs[2], qlimbs[1], qlimbs[0])
    return (q, rem)
}

function int128_digit_value(ch: character) -> integer {
    let code = ch as integer
    if code >= 48 and code <= 57 then { return code - 48 }
    if code >= 97 and code <= 122 then { return code - 97 + 10 }
    if code >= 65 and code <= 90 then { return code - 65 + 10 }
    return -1
}

function int128_digit_char(digit: integer) -> character {
    if digit < 10 then { return (48 + digit) as character }
    return (97 + digit - 10) as character
}

function int128_to_str_radix(value: Int128, radix: integer) -> string {
    if radix < 2 or radix > 36 then {
        _runtime_fail("int128: radix must be between 2 and 36")
    }
    if int128_is_zero(value) then { return "0" }
    let mutable out = ""
    let mutable cur = value
    while not int128_is_zero(cur) {
        let (q, r) = int128_divrem_small(cur, radix)
        out = (int128_digit_char(r) as string) + out
        cur = q
    }
    return out
}

function int128_to_string(value: Int128) -> string {
    return int128_to_str_radix(value, 10)
}

function int128_to_string_signed(value: Int128) -> string {
    if int128_is_negative(value) then {
        return "-" + int128_to_str_radix(int128_neg(value), 10)
    }
    return int128_to_str_radix(value, 10)
}

function int128_from_str_radix(text: string, radix: integer) -> Option<Int128> {
    if radix < 2 or radix > 36 then { return Option.none }
    let n = text.length()
    if n == 0 then { return Option.none }
    let mutable i = 0
    let mutable negative = false
    if text[0] == '-' then {
        negative = true
        i = 1
    } else if text[0] == '+' then {
        i = 1
    }
    if i >= n then { return Option.none }
    let mutable acc = int128_zero()
    let rd = int128_from_u64(radix)
    while i < n {
        let d = int128_digit_value(text[i])
        if d < 0 or d >= radix then { return Option.none }
        acc = int128_add(int128_mul(acc, rd), int128_from_u64(d))
        i = i + 1
    }
    if negative then {
        acc = int128_neg(acc)
    }
    return Option.some(value: acc)
}

function int128_parse(text: string) -> Result<Int128, Error> {
    when int128_from_str_radix(text, 10) is {
        Option.some(value: v) => { return Result.ok(value: v) }
        Option.none => {
            return Result.error(problem: errors.new(kind: ErrorKind.invalid_input, message: "int128: invalid integer"))
        }
    }
}

function int128_from_ascii_bytes(data: Bytes, radix: integer = 10) -> Option<Int128> {
    return int128_from_str_radix(bytes.to_string(data), radix)
}

function int128_pow(base: Int128, exponent: integer) -> Int128 {
    if exponent < 0 then {
        _runtime_fail("int128: negative exponent")
    }
    let mutable result = int128_one()
    let mutable b = base
    let mutable e = exponent
    while e > 0 {
        if (e & 1) == 1 then {
            result = int128_mul(result, b)
        }
        e = e >> 1
        if e > 0 then {
            b = int128_mul(b, b)
        }
    }
    return result
}

function int128_leading_zeros(value: Int128) -> integer {
    if value.l3 != 0 then { return bits.leading_zeros(value.l3) - 32 }
    if value.l2 != 0 then { return 32 + bits.leading_zeros(value.l2) - 32 }
    if value.l1 != 0 then { return 64 + bits.leading_zeros(value.l1) - 32 }
    if value.l0 != 0 then { return 96 + bits.leading_zeros(value.l0) - 32 }
    return 128
}

function int128_trailing_zeros(value: Int128) -> integer {
    if value.l0 != 0 then { return bits.trailing_zeros(value.l0) }
    if value.l1 != 0 then { return 32 + bits.trailing_zeros(value.l1) }
    if value.l2 != 0 then { return 64 + bits.trailing_zeros(value.l2) }
    if value.l3 != 0 then { return 96 + bits.trailing_zeros(value.l3) }
    return 128
}

function int128_count_ones(value: Int128) -> integer {
    return bits.count_ones(value.l0) + bits.count_ones(value.l1) + bits.count_ones(value.l2) + bits.count_ones(value.l3)
}

function int128_count_zeros(value: Int128) -> integer {
    return 128 - int128_count_ones(value)
}

function int128_leading_ones(value: Int128) -> integer {
    return int128_leading_zeros(int128_not(value))
}

function int128_trailing_ones(value: Int128) -> integer {
    return int128_trailing_zeros(int128_not(value))
}

function int128_bit_width(value: Int128) -> integer {
    return 128 - int128_leading_zeros(value)
}

function int128_is_power_of_two(value: Int128) -> boolean {
    return not int128_is_zero(value) and int128_count_ones(value) == 1
}

function int128_next_power_of_two(value: Int128) -> Int128 {
    if int128_is_zero(value) then { return int128_one() }
    if int128_is_power_of_two(value) then { return value }
    let width = int128_bit_width(value)
    return int128_shl(int128_one(), width)
}

function int128_ilog2(value: Int128) -> integer {
    if int128_is_zero(value) then { _runtime_fail("int128: ilog2 of zero") }
    return int128_bit_width(value) - 1
}

function int128_ilog10(value: Int128) -> integer {
    if int128_is_zero(value) then { _runtime_fail("int128: ilog10 of zero") }
    let mutable cur = value
    let mutable count = 0
    let ten = int128_from_u64(10)
    while int128_cmp(cur, ten) >= 0 {
        cur = int128_div(cur, ten)
        count = count + 1
    }
    return count
}

function int128_isqrt(value: Int128) -> Int128 {
    if int128_is_zero(value) then { return int128_zero() }
    let mutable lo = int128_zero()
    let mutable hi = int128_shl(int128_one(), 64)
    let one = int128_one()
    while true {
        let diff = int128_sub(hi, lo)
        if int128_cmp(diff, one) <= 0 then {
            return lo
        }
        let sum = int128_add(lo, hi)
        let mid = int128_shr(sum, 1)
        let sq = int128_mul(mid, mid)
        if int128_cmp(sq, value) <= 0 then {
            lo = mid
        } else {
            hi = mid
        }
    }
    return lo
}

function int128_rotate_left(value: Int128, amount: integer) -> Int128 {
    let mutable n = amount % 128
    if n < 0 then { n = n + 128 }
    if n == 0 then { return value }
    return int128_or(int128_shl(value, n), int128_shr(value, 128 - n))
}

function int128_rotate_right(value: Int128, amount: integer) -> Int128 {
    let mutable n = amount % 128
    if n < 0 then { n = n + 128 }
    if n == 0 then { return value }
    return int128_or(int128_shr(value, n), int128_shl(value, 128 - n))
}

function int128_swap_bytes(value: Int128) -> Int128 {
    let b = int128_to_le_bytes(value)
    return int128_from_be_bytes(b)
}

function int128_reverse_bits(value: Int128) -> Int128 {
    let mutable out = int128_zero()
    let mutable i = 0
    while i < 128 {
        if int128_test_bit(value, i) then {
            out = int128_set_bit(out, 127 - i)
        }
        i = i + 1
    }
    return out
}

function int128_to_le_bytes(value: Int128) -> Bytes {
    let out = bytes.new(16)
    let limbs = [value.l0, value.l1, value.l2, value.l3]
    let mutable i = 0
    while i < 4 {
        let limb = limbs[i]
        bytes.append(out, limb & 255)
        bytes.append(out, (limb >> 8) & 255)
        bytes.append(out, (limb >> 16) & 255)
        bytes.append(out, (limb >> 24) & 255)
        i = i + 1
    }
    return out
}

function int128_byte_at(data: Bytes, index: integer) -> integer {
    when bytes.get(data, index) is {
        Option.some(value: v) => { return v }
        Option.none => { _runtime_fail("int128: byte index out of range") }
    }
}

function int128_from_le_bytes(data: Bytes) -> Int128 {
    if data.length() < 16 then { _runtime_fail("int128: need 16 bytes") }
    let mutable limbs = [0, 0, 0, 0]
    let mutable i = 0
    while i < 4 {
        let base = i * 4
        let b1 = int128_byte_at(data, base)
        let b2 = int128_byte_at(data, base + 1)
        let b3 = int128_byte_at(data, base + 2)
        let b4 = int128_byte_at(data, base + 3)
        limbs[i] = b1 | (b2 << 8) | (b3 << 16) | (b4 << 24)
        i = i + 1
    }
    return int128_make(limbs[0], limbs[1], limbs[2], limbs[3])
}

function int128_to_be_bytes(value: Int128) -> Bytes {
    let le = int128_to_le_bytes(value)
    let out = bytes.new(16)
    let mutable i = 15
    while i >= 0 {
        bytes.append(out, int128_byte_at(le, i))
        i = i - 1
    }
    return out
}

function int128_from_be_bytes(data: Bytes) -> Int128 {
    if data.length() < 16 then { _runtime_fail("int128: need 16 bytes") }
    let out = bytes.new(16)
    let mutable i = 15
    while i >= 0 {
        bytes.append(out, int128_byte_at(data, i))
        i = i - 1
    }
    return int128_from_le_bytes(out)
}

function int128_fits_u64(value: Int128) -> boolean {
    return value.l2 == 0 and value.l3 == 0
}

function int128_fits_i64(value: Int128) -> boolean {
    let mutable sign = 0
    if value.l1 >= INT128_SIGN_BIT then { sign = INT128_LIMB_MASK }
    return value.l2 == sign and value.l3 == sign
}

function int128_checked_to_u64(value: Int128) -> Option<integer> {
    if not int128_fits_u64(value) then { return Option.none }
    return Option.some(value: int128_to_u64_raw(value))
}

function int128_checked_to_i64(value: Int128) -> Option<integer> {
    if not int128_fits_i64(value) then { return Option.none }
    return Option.some(value: int128_to_i64_raw(value))
}

function int128_to_u64(value: Int128) -> integer {
    return int128_to_u64_raw(value)
}

function int128_to_i64(value: Int128) -> integer {
    return int128_to_i64_raw(value)
}

function int128_widen_u64(value: Int128) -> integer {
    return int128_to_u64(value)
}

function int128_abs(value: Int128) -> Int128 {
    if int128_is_negative(value) then { return int128_neg(value) }
    return value
}

function int128_unsigned_abs(value: Int128) -> Int128 {
    return int128_abs(value)
}

function int128_signum(value: Int128) -> Int128 {
    if int128_is_zero(value) then { return int128_zero() }
    if int128_is_negative(value) then { return int128_neg(int128_one()) }
    return int128_one()
}

function int128_abs_diff(a: Int128, b: Int128) -> Int128 {
    if int128_cmp(a, b) >= 0 then { return int128_sub(a, b) }
    return int128_sub(b, a)
}

function int128_midpoint(a: Int128, b: Int128) -> Int128 {
    let xor = int128_xor(a, b)
    let andv = int128_and(a, b)
    return int128_add(int128_shr(xor, 1), andv)
}

function int128_div_ceil(a: Int128, b: Int128) -> Int128 {
    let (q, r) = int128_divrem(a, b)
    if not int128_is_zero(r) then { return int128_add(q, int128_one()) }
    return q
}

function int128_next_multiple_of(a: Int128, b: Int128) -> Int128 {
    let (q, r) = int128_divrem(a, b)
    if int128_is_zero(r) then { return a }
    return int128_mul(int128_add(q, int128_one()), b)
}

function int128_div_trunc_signed(a: Int128, b: Int128) -> Int128 {
    let (q0, r0) = int128_divrem(int128_abs(a), int128_abs(b))
    if int128_is_negative(a) != int128_is_negative(b) then { return int128_neg(q0) }
    return q0
}

function int128_rem_trunc_signed(a: Int128, b: Int128) -> Int128 {
    let (q0, r0) = int128_divrem(int128_abs(a), int128_abs(b))
    if int128_is_negative(a) then { return int128_neg(r0) }
    return r0
}

function int128_div_euclid_signed(a: Int128, b: Int128) -> Int128 {
    let (q0, r0) = int128_divrem(int128_abs(a), int128_abs(b))
    let mutable q = q0
    let mutable r = r0
    if int128_is_negative(a) != int128_is_negative(b) then {
        q = int128_neg(q0)
    }
    if int128_is_negative(a) then {
        r = int128_neg(r0)
    } else {
        r = r0
    }
    if int128_is_negative(r) then {
        if int128_is_positive(b) then {
            q = int128_sub(q, int128_one())
            r = int128_add(r, b)
        } else {
            q = int128_add(q, int128_one())
            r = int128_sub(r, b)
        }
    }
    return q
}

function int128_rem_euclid_signed(a: Int128, b: Int128) -> Int128 {
    let q = int128_div_euclid_signed(a, b)
    return int128_sub(a, int128_mul(q, b))
}

function int128_div_floor_signed(a: Int128, b: Int128) -> Int128 {
    let q = int128_div_trunc_signed(a, b)
    if int128_is_negative(a) != int128_is_negative(b) and not int128_eq(int128_mul(q, b), a) then {
        return int128_sub(q, int128_one())
    }
    return q
}

// ---- checked / wrapping / saturating / overflowing / strict wrappers ----
// Signed variants below operate on two's complement i128 when `signed` is
// true.  The helpers take explicit `signed` flags so the mapping layer can
// dispatch by type, while u128/i128 entry points wrap them.

function int128_checked_add(a: Int128, b: Int128, signed: boolean) -> Option<Int128> {
    let s = int128_add(a, b)
    if signed then {
        let an = int128_is_negative(a)
        let bn = int128_is_negative(b)
        let sn = int128_is_negative(s)
        if an == bn and sn != an then { return Option.none }
        return Option.some(value: s)
    }
    if int128_cmp(s, a) < 0 then { return Option.none }
    return Option.some(value: s)
}

function int128_checked_sub(a: Int128, b: Int128, signed: boolean) -> Option<Int128> {
    let s = int128_sub(a, b)
    if signed then {
        let an = int128_is_negative(a)
        let bn = int128_is_negative(b)
        let sn = int128_is_negative(s)
        if an != bn and sn != an then { return Option.none }
        return Option.some(value: s)
    }
    if int128_cmp(a, b) < 0 then { return Option.none }
    return Option.some(value: s)
}

function int128_checked_mul(a: Int128, b: Int128, signed: boolean) -> Option<Int128> {
    let p = int128_mul(a, b)
    if not signed then {
        if int128_is_zero(a) or int128_is_zero(b) then { return Option.some(value: p) }
        let (q, r) = int128_divrem(p, b)
        if not int128_is_zero(r) or not int128_eq(q, a) then { return Option.none }
        return Option.some(value: p)
    }
    if int128_is_zero(a) or int128_is_zero(b) then { return Option.some(value: p) }
    let ua = int128_abs(a)
    let ub = int128_abs(b)
    let up = int128_mul(ua, ub)
    let (q, r) = int128_divrem(up, ub)
    if not int128_is_zero(r) or not int128_eq(q, ua) then { return Option.none }
    let neg = int128_is_negative(a) != int128_is_negative(b)
    if neg then {
        if int128_cmp(up, int128_min()) > 0 then { return Option.none }
        return Option.some(value: int128_neg(up))
    }
    if int128_cmp(up, int128_max_signed()) > 0 then { return Option.none }
    return Option.some(value: up)
}

function int128_checked_neg(a: Int128, signed: boolean) -> Option<Int128> {
    if signed and int128_eq(a, int128_min()) then { return Option.none }
    return Option.some(value: int128_neg(a))
}

function int128_checked_abs(a: Int128) -> Option<Int128> {
    if int128_eq(a, int128_min()) then { return Option.none }
    if int128_is_negative(a) then { return Option.some(value: int128_neg(a)) }
    return Option.some(value: a)
}

function int128_checked_div(a: Int128, b: Int128, signed: boolean) -> Option<Int128> {
    if int128_is_zero(b) then { return Option.none }
    if signed then {
        if int128_eq(a, int128_min()) and int128_eq(b, int128_neg(int128_one())) then { return Option.none }
        let q = int128_div_trunc_signed(a, b)
        return Option.some(value: q)
    }
    return Option.some(value: int128_div(a, b))
}

function int128_checked_rem(a: Int128, b: Int128, signed: boolean) -> Option<Int128> {
    if int128_is_zero(b) then { return Option.none }
    if signed and int128_eq(a, int128_min()) and int128_eq(b, int128_neg(int128_one())) then { return Option.none }
    if not signed then { return Option.some(value: int128_rem(a, b)) }
    return Option.some(value: int128_rem_trunc_signed(a, b))
}

function int128_checked_div_euclid(a: Int128, b: Int128) -> Option<Int128> {
    if int128_is_zero(b) then { return Option.none }
    if int128_eq(a, int128_min()) and int128_eq(b, int128_neg(int128_one())) then { return Option.none }
    return Option.some(value: int128_div_euclid_signed(a, b))
}

function int128_checked_rem_euclid(a: Int128, b: Int128) -> Option<Int128> {
    if int128_is_zero(b) then { return Option.none }
    if int128_eq(a, int128_min()) and int128_eq(b, int128_neg(int128_one())) then { return Option.none }
    return Option.some(value: int128_rem_euclid_signed(a, b))
}

function int128_checked_div_exact(a: Int128, b: Int128, signed: boolean) -> Option<Int128> {
    when int128_checked_div(a, b, signed) is {
        Option.some(value: q) => {
            if not int128_eq(int128_mul(q, b), a) then { return Option.none }
            return Option.some(value: q)
        }
        Option.none => { return Option.none }
    }
}

function int128_checked_pow(a: Int128, exponent: integer, signed: boolean) -> Option<Int128> {
    if exponent < 0 then { return Option.none }
    let mutable result = int128_one()
    let mutable b = a
    let mutable e = exponent
    while e > 0 {
        if (e & 1) == 1 then {
            when int128_checked_mul(result, b, signed) is {
                Option.some(value: v) => { result = v }
                Option.none => { return Option.none }
            }
        }
        e = e >> 1
        if e > 0 then {
            when int128_checked_mul(b, b, signed) is {
                Option.some(value: v) => { b = v }
                Option.none => { return Option.none }
            }
        }
    }
    return Option.some(value: result)
}

function int128_checked_shl(a: Int128, amount: integer) -> Option<Int128> {
    if amount < 0 or amount >= 128 then { return Option.none }
    if int128_is_zero(a) then { return Option.some(value: a) }
    if amount > 0 and int128_cmp(int128_shr(int128_shl(a, amount), amount), a) != 0 then {
        return Option.none
    }
    return Option.some(value: int128_shl(a, amount))
}

function int128_checked_shr(a: Int128, amount: integer) -> Option<Int128> {
    if amount < 0 or amount >= 128 then { return Option.none }
    return Option.some(value: int128_shr(a, amount))
}

function int128_checked_next_power_of_two(a: Int128) -> Option<Int128> {
    if int128_cmp(a, int128_one()) <= 0 then { return Option.some(value: int128_one()) }
    let p = int128_next_power_of_two(a)
    if int128_is_zero(p) then { return Option.none }
    return Option.some(value: p)
}

function int128_checked_ilog2(a: Int128) -> Option<Int128> {
    if int128_is_zero(a) then { return Option.none }
    return Option.some(value: int128_from_u64(int128_bit_width(a) - 1))
}

function int128_checked_ilog10(a: Int128) -> Option<Int128> {
    if int128_is_zero(a) then { return Option.none }
    return Option.some(value: int128_from_u64(int128_ilog10(a)))
}

function int128_checked_ilog(a: Int128, base: integer) -> Option<Int128> {
    if int128_is_zero(a) or base < 2 then { return Option.none }
    let b = int128_from_u64(base)
    let mutable cur = a
    let mutable n = 0
    while int128_cmp(cur, b) >= 0 {
        cur = int128_div(cur, b)
        n = n + 1
    }
    return Option.some(value: int128_from_u64(n))
}

function int128_checked_isqrt(a: Int128) -> Option<Int128> {
    return Option.some(value: int128_isqrt(a))
}

function int128_checked_next_multiple_of(a: Int128, b: Int128) -> Option<Int128> {
    if int128_is_zero(b) then { return Option.none }
    return Option.some(value: int128_next_multiple_of(a, b))
}

function int128_wrapping_add(a: Int128, b: Int128) -> Int128 { return int128_add(a, b) }
function int128_wrapping_sub(a: Int128, b: Int128) -> Int128 { return int128_sub(a, b) }
function int128_wrapping_mul(a: Int128, b: Int128) -> Int128 { return int128_mul(a, b) }
function int128_wrapping_neg(a: Int128) -> Int128 { return int128_neg(a) }
function int128_wrapping_not(a: Int128) -> Int128 { return int128_not(a) }
function int128_wrapping_shl(a: Int128, amount: integer) -> Int128 {
    return int128_shl(a, amount % 128)
}
function int128_wrapping_shr(a: Int128, amount: integer) -> Int128 {
    return int128_shr(a, amount % 128)
}
function int128_wrapping_div(a: Int128, b: Int128, signed: boolean) -> Int128 {
    if not signed then { return int128_div(a, b) }
    if int128_eq(a, int128_min()) and int128_eq(b, int128_neg(int128_one())) then { return a }
    return int128_div_trunc_signed(a, b)
}
function int128_wrapping_rem(a: Int128, b: Int128, signed: boolean) -> Int128 {
    if not signed then { return int128_rem(a, b) }
    if int128_eq(a, int128_min()) and int128_eq(b, int128_neg(int128_one())) then { return int128_zero() }
    return int128_rem_trunc_signed(a, b)
}
function int128_wrapping_pow(a: Int128, exponent: integer) -> Int128 {
    if exponent < 0 then { _runtime_fail("int128: negative exponent") }
    return int128_pow(a, exponent)
}
function int128_wrapping_abs(a: Int128) -> Int128 { return int128_abs(a) }

function int128_saturating_add(a: Int128, b: Int128, signed: boolean) -> Int128 {
    when int128_checked_add(a, b, signed) is {
        Option.some(value: v) => { return v }
        Option.none => {
            if signed then {
                if int128_is_negative(a) then { return int128_min() }
                return int128_max_signed()
            }
            return int128_max()
        }
    }
}
function int128_saturating_sub(a: Int128, b: Int128, signed: boolean) -> Int128 {
    when int128_checked_sub(a, b, signed) is {
        Option.some(value: v) => { return v }
        Option.none => {
            if signed then {
                if int128_is_negative(a) then { return int128_min() }
                return int128_max_signed()
            }
            return int128_zero()
        }
    }
}
function int128_saturating_mul(a: Int128, b: Int128, signed: boolean) -> Int128 {
    when int128_checked_mul(a, b, signed) is {
        Option.some(value: v) => { return v }
        Option.none => {
            if not signed then { return int128_max() }
            let neg = int128_is_negative(a) != int128_is_negative(b)
            if neg then { return int128_min() }
            return int128_max_signed()
        }
    }
}
function int128_saturating_neg(a: Int128) -> Int128 {
    if int128_eq(a, int128_min()) then { return int128_max_signed() }
    return int128_neg(a)
}
function int128_saturating_abs(a: Int128) -> Int128 {
    if int128_eq(a, int128_min()) then { return int128_max_signed() }
    return int128_abs(a)
}
function int128_saturating_div(a: Int128, b: Int128) -> Int128 {
    if int128_is_zero(b) then {
        if int128_is_negative(a) then { return int128_min() }
        return int128_max_signed()
    }
    if int128_eq(a, int128_min()) and int128_eq(b, int128_neg(int128_one())) then { return int128_max_signed() }
    return int128_div_trunc_signed(a, b)
}
function int128_saturating_pow(a: Int128, exponent: integer, signed: boolean) -> Int128 {
    when int128_checked_pow(a, exponent, signed) is {
        Option.some(value: v) => { return v }
        Option.none => {
            if signed then {
                if int128_is_negative(a) and ((exponent & 1) == 1) then { return int128_min() }
                return int128_max_signed()
            }
            return int128_max()
        }
    }
}

function int128_overflowing_add(a: Int128, b: Int128, signed: boolean) -> (Int128, boolean) {
    let s = int128_add(a, b)
    when int128_checked_add(a, b, signed) is {
        Option.some(value: v) => { return (s, false) }
        Option.none => { return (s, true) }
    }
}
function int128_overflowing_sub(a: Int128, b: Int128, signed: boolean) -> (Int128, boolean) {
    let s = int128_sub(a, b)
    when int128_checked_sub(a, b, signed) is {
        Option.some(value: v) => { return (s, false) }
        Option.none => { return (s, true) }
    }
}
function int128_overflowing_mul(a: Int128, b: Int128, signed: boolean) -> (Int128, boolean) {
    let s = int128_mul(a, b)
    when int128_checked_mul(a, b, signed) is {
        Option.some(value: v) => { return (s, false) }
        Option.none => { return (s, true) }
    }
}
function int128_overflowing_neg(a: Int128) -> (Int128, boolean) {
    return (int128_neg(a), int128_eq(a, int128_min()))
}
function int128_overflowing_abs(a: Int128) -> (Int128, boolean) {
    return (int128_abs(a), int128_eq(a, int128_min()))
}
function int128_overflowing_div(a: Int128, b: Int128, signed: boolean) -> (Int128, boolean) {
    if int128_is_zero(b) then {
        if signed and int128_is_negative(a) then { return (int128_min(), true) }
        return (int128_max(), true)
    }
    if not signed then { return (int128_div(a, b), false) }
    if int128_eq(a, int128_min()) and int128_eq(b, int128_neg(int128_one())) then { return (a, true) }
    return (int128_div_trunc_signed(a, b), false)
}
function int128_overflowing_div_euclid(a: Int128, b: Int128) -> (Int128, boolean) {
    if int128_is_zero(b) then { return (int128_zero(), true) }
    if int128_eq(a, int128_min()) and int128_eq(b, int128_neg(int128_one())) then { return (a, true) }
    return (int128_div_euclid_signed(a, b), false)
}
function int128_overflowing_rem(a: Int128, b: Int128, signed: boolean) -> (Int128, boolean) {
    if int128_is_zero(b) then { return (int128_zero(), true) }
    if not signed then { return (int128_rem(a, b), false) }
    if int128_eq(a, int128_min()) and int128_eq(b, int128_neg(int128_one())) then { return (int128_zero(), true) }
    return (int128_rem_trunc_signed(a, b), false)
}
function int128_overflowing_rem_euclid(a: Int128, b: Int128) -> (Int128, boolean) {
    if int128_is_zero(b) then { return (int128_zero(), true) }
    if int128_eq(a, int128_min()) and int128_eq(b, int128_neg(int128_one())) then { return (int128_zero(), true) }
    return (int128_rem_euclid_signed(a, b), false)
}
function int128_overflowing_pow(a: Int128, exponent: integer, signed: boolean) -> (Int128, boolean) {
    if exponent < 0 then { return (int128_zero(), true) }
    let p = int128_pow(a, exponent)
    when int128_checked_pow(a, exponent, signed) is {
        Option.some(value: v) => { return (p, false) }
        Option.none => { return (p, true) }
    }
}
function int128_overflowing_shl(a: Int128, amount: integer) -> (Int128, boolean) {
    if amount < 0 or amount >= 128 then { return (int128_zero(), true) }
    return (int128_shl(a, amount), false)
}
function int128_overflowing_shr(a: Int128, amount: integer) -> (Int128, boolean) {
    if amount < 0 or amount >= 128 then { return (int128_zero(), true) }
    return (int128_shr(a, amount), false)
}

function int128_strict_add(a: Int128, b: Int128, signed: boolean) -> Int128 {
    when int128_checked_add(a, b, signed) is {
        Option.some(value: v) => { return v }
        Option.none => { _runtime_fail("int128: strict_add overflow") }
    }
}
function int128_strict_sub(a: Int128, b: Int128, signed: boolean) -> Int128 {
    when int128_checked_sub(a, b, signed) is {
        Option.some(value: v) => { return v }
        Option.none => { _runtime_fail("int128: strict_sub overflow") }
    }
}
function int128_strict_mul(a: Int128, b: Int128, signed: boolean) -> Int128 {
    when int128_checked_mul(a, b, signed) is {
        Option.some(value: v) => { return v }
        Option.none => { _runtime_fail("int128: strict_mul overflow") }
    }
}
function int128_strict_neg(a: Int128) -> Int128 {
    if int128_eq(a, int128_min()) then { _runtime_fail("int128: strict_neg overflow") }
    return int128_neg(a)
}
function int128_strict_abs(a: Int128) -> Int128 {
    if int128_eq(a, int128_min()) then { _runtime_fail("int128: strict_abs overflow") }
    return int128_abs(a)
}
function int128_strict_div(a: Int128, b: Int128) -> Int128 {
    when int128_checked_div(a, b, true) is {
        Option.some(value: v) => { return v }
        Option.none => { _runtime_fail("int128: strict_div overflow or zero") }
    }
}
function int128_strict_rem(a: Int128, b: Int128) -> Int128 {
    when int128_checked_rem(a, b, true) is {
        Option.some(value: v) => { return v }
        Option.none => { _runtime_fail("int128: strict_rem overflow or zero") }
    }
}
function int128_strict_pow(a: Int128, exponent: integer, signed: boolean) -> Int128 {
    when int128_checked_pow(a, exponent, signed) is {
        Option.some(value: v) => { return v }
        Option.none => { _runtime_fail("int128: strict_pow overflow") }
    }
}
function int128_strict_shl(a: Int128, amount: integer) -> Int128 {
    when int128_checked_shl(a, amount) is {
        Option.some(value: v) => { return v }
        Option.none => { _runtime_fail("int128: strict_shl overflow") }
    }
}
function int128_strict_shr(a: Int128, amount: integer) -> Int128 {
    when int128_checked_shr(a, amount) is {
        Option.some(value: v) => { return v }
        Option.none => { _runtime_fail("int128: strict_shr overflow") }
    }
}

function int128_unchecked_add(a: Int128, b: Int128) -> Int128 { return int128_add(a, b) }
function int128_unchecked_sub(a: Int128, b: Int128) -> Int128 { return int128_sub(a, b) }
function int128_unchecked_mul(a: Int128, b: Int128) -> Int128 { return int128_mul(a, b) }
function int128_unchecked_neg(a: Int128) -> Int128 { return int128_neg(a) }
function int128_unchecked_shl(a: Int128, amount: integer) -> Int128 { return int128_shl(a, amount % 128) }
function int128_unchecked_shr(a: Int128, amount: integer) -> Int128 { return int128_shr(a, amount % 128) }
function int128_unchecked_div_exact(a: Int128, b: Int128) -> Int128 {
    return int128_div_trunc_signed(a, b)
}

function int128_funnel_shl(a: Int128, b: Int128, amount: integer) -> Int128 {
    let n = amount % 128
    if n == 0 then { return a }
    return int128_or(int128_shl(a, n), int128_shr(b, 128 - n))
}
function int128_funnel_shr(a: Int128, b: Int128, amount: integer) -> Int128 {
    let n = amount % 128
    if n == 0 then { return b }
    return int128_or(int128_shr(b, n), int128_shl(a, 128 - n))
}
function int128_unbounded_shl(a: Int128, amount: integer) -> Int128 {
    if amount < 0 then { return int128_zero() }
    if amount >= 128 then { return int128_zero() }
    return int128_shl(a, amount)
}
function int128_unbounded_shr(a: Int128, amount: integer) -> Int128 {
    if amount < 0 then { return int128_shr_signed(a, 127) }
    if amount >= 128 then {
        if int128_is_negative(a) then { return int128_max() }
        return int128_zero()
    }
    return int128_shr_signed(a, amount)
}
function int128_highest_one(a: Int128) -> Int128 {
    if int128_is_zero(a) then { return int128_zero() }
    return int128_shl(int128_one(), int128_bit_width(a) - 1)
}
function int128_lowest_one(a: Int128) -> Int128 {
    if int128_is_zero(a) then { return int128_zero() }
    return int128_shl(int128_one(), int128_trailing_zeros(a))
}
function int128_isolate_highest_one(a: Int128) -> Int128 { return int128_highest_one(a) }
function int128_isolate_lowest_one(a: Int128) -> Int128 { return int128_lowest_one(a) }

function int128_from_be(a: Int128, width: integer, signed: boolean) -> Int128 {
    return int128_normalize(int128_swap_bytes_width(a, width), width, signed)
}
function int128_from_le(a: Int128, width: integer, signed: boolean) -> Int128 {
    return int128_normalize(a, width, signed)
}
function int128_to_be(a: Int128, width: integer, signed: boolean) -> Int128 {
    return int128_normalize(int128_swap_bytes_width(a, width), width, signed)
}
function int128_to_le(a: Int128, width: integer, signed: boolean) -> Int128 {
    return int128_normalize(a, width, signed)
}
function int128_swap_bytes_width(a: Int128, width: integer) -> Int128 {
    if width == 16 then {
        let b = a.l0 & 65535
        let swapped = ((b & 255) << 8) | ((b >> 8) & 255)
        return int128_from_u64(swapped)
    }
    if width == 32 then {
        let b = a.l0
        let swapped = ((b & 255) << 24) | (((b >> 8) & 255) << 16) | (((b >> 16) & 255) << 8) | ((b >> 24) & 255)
        return int128_from_u64(swapped)
    }
    if width == 64 then {
        let b = int128_lo(a)
        let mutable swapped = 0
        swapped = swapped | ((b & 255) << 56)
        swapped = swapped | (((b >> 8) & 255) << 48)
        swapped = swapped | (((b >> 16) & 255) << 40)
        swapped = swapped | (((b >> 24) & 255) << 32)
        swapped = swapped | (((b >> 32) & 255) << 24)
        swapped = swapped | (((b >> 40) & 255) << 16)
        swapped = swapped | (((b >> 48) & 255) << 8)
        swapped = swapped | ((b >> 56) & 255)
        return int128_from_u64(swapped)
    }
    return int128_swap_bytes(a)
}
function int128_normalize(a: Int128, width: integer, signed: boolean) -> Int128 {
    if width >= 128 then { return a }
    if width <= 0 then { return int128_zero() }
    let mask = int128_sub(int128_shl(int128_one(), width), int128_one())
    let v = int128_and(a, mask)
    if signed and int128_test_bit(v, width - 1) then {
        let signmask = int128_not(mask)
        return int128_or(v, signmask)
    }
    return v
}

function int128_widen_u64_to_int128(value: integer) -> Int128 {
    return int128_from_u64(value)
}
function int128_widen_i64_to_int128(value: integer) -> Int128 {
    return int128_from_i64(value)
}
function int128_truncate(a: Int128, width: integer) -> Int128 {
    return int128_normalize(a, width, false)
}
function int128_cast_signed(a: Int128) -> Int128 { return a }
function int128_cast_unsigned(a: Int128) -> Int128 { return a }
function int128_extract_bits(a: Int128, start: integer, length: integer) -> Int128 {
    return int128_and(int128_shr(a, start), int128_sub(int128_shl(int128_one(), length), int128_one()))
}
function int128_deposit_bits(a: Int128, start: integer, length: integer, value: Int128) -> Int128 {
    let mask = int128_sub(int128_shl(int128_one(), length), int128_one())
    let field = int128_and(mask, value)
    let cleared = int128_and(a, int128_not(int128_shl(mask, start)))
    return int128_or(cleared, int128_shl(field, start))
}

// Byte-oriented checked conversions used by i128/u128 from_be_bytes etc.
function int128_from_be_bytes_w(base: Bytes) -> Int128 { return int128_from_be_bytes(base) }
function int128_from_le_bytes_w(base: Bytes) -> Int128 { return int128_from_le_bytes(base) }
function int128_to_be_bytes_w(base: Int128) -> Bytes { return int128_to_be_bytes(base) }
function int128_to_le_bytes_w(base: Int128) -> Bytes { return int128_to_le_bytes(base) }
function int128_from_u64_checked(value: integer) -> Option<Int128> {
    if value < 0 then { return Option.none }
    return Option.some(value: int128_from_u64(value))
}
function int128_from_i64_checked(value: integer) -> Option<Int128> {
    return Option.some(value: int128_from_i64(value))
}

function int128_carrying_add(a: Int128, b: Int128, signed: boolean) -> (Int128, boolean) {
    let s = int128_add(a, b)
    let carry = int128_cmp(s, a) < 0
    if signed then {
        let an = int128_is_negative(a)
        let bn = int128_is_negative(b)
        let sn = int128_is_negative(s)
        return (s, an == bn and sn != an)
    }
    return (s, carry)
}

function int128_borrowing_sub(a: Int128, b: Int128, signed: boolean) -> (Int128, boolean) {
    let s = int128_sub(a, b)
    let borrow = int128_cmp(a, b) < 0
    if signed then {
        let an = int128_is_negative(a)
        let bn = int128_is_negative(b)
        let sn = int128_is_negative(s)
        return (s, an != bn and sn != an)
    }
    return (s, borrow)
}

function int128_carryless_mul(a: Int128, b: Int128, signed: boolean) -> Int128 {
    let mutable result = int128_zero()
    let mutable i = 0
    while i < 128 {
        if int128_test_bit(b, i) then {
            result = int128_xor(result, int128_shl(a, i))
        }
        i = i + 1
    }
    return result
}

function int128_is_multiple_of(a: Int128, b: Int128) -> boolean {
    if int128_is_zero(b) then { return int128_is_zero(a) }
    let (q, r) = int128_divrem(a, b)
    return int128_is_zero(r)
}

function int128_ilog(value: Int128, base: integer) -> integer {
    if int128_is_zero(value) or base < 2 then { _runtime_fail("int128: ilog requires positive value and base >= 2") }
    let b = int128_from_u64(base)
    let mutable cur = value
    let mutable n = 0
    while int128_cmp(cur, b) >= 0 {
        cur = int128_div(cur, b)
        n = n + 1
    }
    return n
}

function int128_shl_exact(a: Int128, amount: integer) -> Option<Int128> {
    return int128_checked_shl(a, amount)
}

function int128_shr_exact(a: Int128, amount: integer) -> Option<Int128> {
    return int128_checked_shr(a, amount)
}

function int128_from_ne_bytes(data: Bytes) -> Int128 {
    return int128_from_le_bytes(data)
}

function int128_to_ne_bytes(value: Int128) -> Bytes {
    return int128_to_le_bytes(value)
}

function int128_format_into(value: Int128) -> string {
    return int128_to_string(value)
}

function int128_to_u64_saturating(value: Int128, signed: boolean) -> integer {
    if signed then {
        if int128_is_negative(value) then { return 0 }
        when int128_checked_to_u64(value) is {
            Option.some(value: v) => { return v }
            Option.none => { return limits.INTEGER_MAX }
        }
    }
    when int128_checked_to_u64(value) is {
        Option.some(value: v) => { return v }
        Option.none => { return limits.INTEGER_MAX }
    }
}

function int128_to_i64_saturating(value: Int128) -> integer {
    when int128_checked_to_i64(value) is {
        Option.some(value: v) => { return v }
        Option.none => {
            if int128_is_negative(value) then { return limits.INTEGER_MIN }
            return limits.INTEGER_MAX
        }
    }
}

function int128_clamp_magnitude(value: Int128, lo: Int128, hi: Int128) -> Int128 {
    let mag = int128_abs(value)
    let mutable clamped = mag
    if int128_cmp(clamped, lo) < 0 then { clamped = lo }
    if int128_cmp(clamped, hi) > 0 then { clamped = hi }
    return clamped
}

function int128_wrapping_next_power_of_two(a: Int128) -> Int128 {
    if int128_is_zero(a) or a.l0 > 1 or a.l1 != 0 or a.l2 != 0 or a.l3 != 0 then {
        if int128_is_zero(a) then { return int128_one() }
    }
    return int128_next_power_of_two(a)
}

function int128_checked_cast_u64(value: Int128) -> Option<integer> {
    return int128_checked_to_u64(value)
}

function int128_checked_cast_i64(value: Int128) -> Option<integer> {
    return int128_checked_to_i64(value)
}

function int128_wrapping_cast_u64(value: Int128) -> integer {
    return int128_to_u64_raw(value)
}

function int128_wrapping_cast_i64(value: Int128) -> integer {
    return int128_to_i64_raw(value)
}

function int128_div_exact(a: Int128, b: Int128, signed: boolean) -> Int128 {
    let q = int128_wrapping_div(a, b, signed)
    if not int128_eq(int128_mul(q, b), a) then {
        _runtime_fail("int128: division is not exact")
    }
    return q
}

function int128_carrying_mul(a: Int128, b: Int128, c: Int128) -> (Int128, Int128) {
    let al = int128_u16_limbs(a)
    let bl = int128_u16_limbs(b)
    let cl = int128_u16_limbs(c)
    let mutable acc: [integer] = [0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0]
    let mutable i = 0
    while i < 8 {
        let mutable j = 0
        while j < 8 {
            acc[i + j] = acc[i + j] + al[i] * bl[j]
            j = j + 1
        }
        i = i + 1
    }
    i = 0
    while i < 8 {
        acc[i] = acc[i] + cl[i]
        i = i + 1
    }
    let mutable carry = 0
    i = 0
    while i < 16 {
        let v = acc[i] + carry
        acc[i] = v & 65535
        carry = v >> 16
        i = i + 1
    }
    let mutable low_limbs: [integer] = [0, 0, 0, 0, 0, 0, 0, 0]
    let mutable high_limbs: [integer] = [0, 0, 0, 0, 0, 0, 0, 0]
    i = 0
    while i < 8 {
        low_limbs[i] = acc[i]
        high_limbs[i] = acc[i + 8]
        i = i + 1
    }
    return (int128_from_u16_limbs(low_limbs), int128_from_u16_limbs(high_limbs))
}
