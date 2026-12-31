// X standard library: portable 64-bit bit operations (module bits)
//
// X integers are signed 64-bit two's-complement values; functions that
// return a bit pattern wider than 63 bits return it as an integer bit pattern.

module bits

import errors

// Pure X implementations of the 64-bit bit operations (two's-complement bit
// pattern semantics).  No runtime bit primitives are used, so `bits` and
// everything above it stay within plain X integer arithmetic.
function bits_internal_lz64(value: integer) -> integer {
    if value == 0 then { return 64 }
    let mutable n = 0
    let mutable i = 63
    while i >= 0 {
        if ((value >> i) & 1) == 1 then {
            return n
        }
        n += 1
        i -= 1
    }
    return 64
}

function bits_internal_tz64(value: integer) -> integer {
    if value == 0 then { return 64 }
    let mutable n = 0
    while n < 64 {
        if ((value >> n) & 1) == 1 then {
            return n
        }
        n += 1
    }
    return 64
}

function bits_internal_pop64(value: integer) -> integer {
    let mutable n = 0
    let mutable i = 0
    while i < 64 {
        if ((value >> i) & 1) == 1 then {
            n += 1
        }
        i += 1
    }
    return n
}

function bits_internal_bw64(value: integer) -> integer {
    if value == 0 then { return 0 }
    return 64 - bits_internal_lz64(value)
}

function bits_internal_mask_width(width: integer) -> integer {
    if width <= 0 then { return 0 }
    if width >= 64 then { return -1 }
    if width == 63 then { return 9223372036854775807 }
    return (1 << width) - 1
}

// 64-bit wrapping helpers assembled from 16-bit limbs so no signed overflow
// can occur in X integer arithmetic.
function bits_internal_limb(value: integer, index: integer) -> integer {
    return (value >> (16 * index)) & 65535
}

function bits_internal_join4(l0: integer, l1: integer, l2: integer, l3: integer) -> integer {
    return l0 | (l1 << 16) | (l2 << 32) | (l3 << 48)
}

function bits_internal_add64(a: integer, b: integer) -> (integer, integer) {
    let r0 = a & 65535
    let r1 = (a >> 16) & 65535
    let r2 = (a >> 32) & 65535
    let r3 = (a >> 48) & 65535
    let b0 = b & 65535
    let b1 = (b >> 16) & 65535
    let b2 = (b >> 32) & 65535
    let b3 = (b >> 48) & 65535
    let s0 = r0 + b0
    let l0 = s0 & 65535
    let c0 = s0 >> 16
    let s1 = r1 + b1 + c0
    let l1 = s1 & 65535
    let c1 = s1 >> 16
    let s2 = r2 + b2 + c1
    let l2 = s2 & 65535
    let c2 = s2 >> 16
    let s3 = r3 + b3 + c2
    let l3 = s3 & 65535
    let c3 = s3 >> 16
    return (bits_internal_join4(l0, l1, l2, l3), c3)
}

function bits_internal_sub64(a: integer, b: integer) -> (integer, integer) {
    let r0 = a & 65535
    let r1 = (a >> 16) & 65535
    let r2 = (a >> 32) & 65535
    let r3 = (a >> 48) & 65535
    let b0 = b & 65535
    let b1 = (b >> 16) & 65535
    let b2 = (b >> 32) & 65535
    let b3 = (b >> 48) & 65535
    let mutable d0 = r0 - b0
    let mutable borrow = 0
    if d0 < 0 then { d0 += 65536; borrow = 1 }
    let mutable d1 = r1 - b1 - borrow
    borrow = 0
    if d1 < 0 then { d1 += 65536; borrow = 1 }
    let mutable d2 = r2 - b2 - borrow
    borrow = 0
    if d2 < 0 then { d2 += 65536; borrow = 1 }
    let mutable d3 = r3 - b3 - borrow
    borrow = 0
    if d3 < 0 then { d3 += 65536; borrow = 1 }
    return (bits_internal_join4(d0, d1, d2, d3), borrow)
}

function bits_internal_rotl(value: integer, count: integer) -> integer {
    let r = ((count % 64) + 64) % 64
    if r == 0 then { return value }
    let left = value << r
    let right = (value >> (64 - r)) & bits_internal_mask_width(r)
    return left | right
}

function bits_internal_rotr(value: integer, count: integer) -> integer {
    let r = ((count % 64) + 64) % 64
    if r == 0 then { return value }
    let right = (value >> r) & bits_internal_mask_width(64 - r)
    let left = value << (64 - r)
    return right | left
}

function bits_internal_reverse_bits64(value: integer) -> integer {
    let mutable out = 0
    let mutable i = 0
    while i < 64 {
        out = (out << 1) | ((value >> i) & 1)
        i += 1
    }
    return out
}

function bits_internal_reverse_bytes64(value: integer) -> integer {
    // Assemble from the least-significant byte upward so the most-significant
    // output byte comes from the lowest input byte.
    let mutable out = 0
    let mutable i = 0
    while i < 8 {
        out = (out << 8) | ((value >> (8 * i)) & 255)
        i += 1
    }
    return out
}

function bits_internal_lz_width(value: integer, width: integer) -> integer {
    if width <= 0 then { return 0 }
    let mutable w = width
    if w > 64 then { w = 64 }
    let x = value & bits_internal_mask_width(w)
    if x == 0 then { return w }
    let lz = bits_internal_lz64(x)
    let overhead = 64 - w
    if lz < overhead then { return 0 }
    return lz - overhead
}

function bits_internal_tz_width(value: integer, width: integer) -> integer {
    if width <= 0 then { return 0 }
    let mutable w = width
    if w > 64 then { w = 64 }
    let x = value & bits_internal_mask_width(w)
    if x == 0 then { return w }
    let tz = bits_internal_tz64(x)
    if tz > w then { return w }
    return tz
}

function bits_internal_pop_width(value: integer, width: integer) -> integer {
    if width <= 0 then { return 0 }
    let x = value & bits_internal_mask_width(width)
    return bits_internal_pop64(x)
}

function bits_internal_bw_width(value: integer, width: integer) -> integer {
    if width <= 0 then { return 0 }
    let x = value & bits_internal_mask_width(width)
    if x == 0 then { return 0 }
    let bw = 64 - bits_internal_lz64(x)
    if bw > width then { return width }
    return bw
}

function bits_internal_first_leading_zero64(value: integer) -> integer {
    if value == 0 then { return 64 }
    let inv = value ^ -1
    if inv == 0 then { return 0 }
    return bits_internal_lz64(inv) + 1
}

function bits_internal_first_leading_one64(value: integer) -> integer {
    if value == 0 then { return 0 }
    return bits_internal_lz64(value) + 1
}

function bits_internal_first_trailing_zero64(value: integer) -> integer {
    if value == 0 then { return 64 }
    let inv = value ^ -1
    if inv == 0 then { return 0 }
    return bits_internal_tz64(inv) + 1
}

function bits_internal_first_trailing_one64(value: integer) -> integer {
    if value == 0 then { return 0 }
    return bits_internal_tz64(value) + 1
}

function bits_internal_add_width(a: integer, b: integer, width: integer) -> (integer, integer) {
    let mask = bits_internal_mask_width(width)
    let ma = a & mask
    let mb = b & mask
    let (sum, carry64) = bits_internal_add64(ma, mb)
    let result = sum & mask
    let mutable carry = carry64
    if width < 64 then {
        if width <= 0 then {
            carry = 0
        } else {
            carry = (sum >> width) & 1
        }
    }
    return (result, carry)
}

function bits_internal_sub_width(a: integer, b: integer, width: integer) -> (integer, integer) {
    let mask = bits_internal_mask_width(width)
    let ma = a & mask
    let mb = b & mask
    let (diff, borrow) = bits_internal_sub64(ma, mb)
    return (diff & mask, borrow)
}

function bits_internal_mul_width(a: integer, b: integer, width: integer) -> (integer, integer) {
    if width == 32 then {
        let x = a & 4294967295
        let y = b & 4294967295
        let mutable limbs: [integer] = [0, 0, 0, 0]
        let mutable i = 0
        while i < 2 {
            let ai = (x >> (16 * i)) & 65535
            let mutable carry = 0
            let mutable j = 0
            while j < 2 {
                let bj = (y >> (16 * j)) & 65535
                let pos = i + j
                let t = limbs[pos] + ai * bj + carry
                limbs[pos] = t & 65535
                carry = t >> 16
                j += 1
            }
            limbs[i + 2] = limbs[i + 2] + carry
            i += 1
        }
        let low = limbs[0] | (limbs[1] << 16)
        let high = limbs[2] | (limbs[3] << 16)
        return (low, high)
    }
    let mutable limbs: [integer] = [0, 0, 0, 0, 0, 0, 0, 0]
    let mutable i = 0
    while i < 4 {
        let ai = (a >> (16 * i)) & 65535
        let mutable carry = 0
        let mutable j = 0
        while j < 4 {
            let bj = (b >> (16 * j)) & 65535
            let pos = i + j
            let t = limbs[pos] + ai * bj + carry
            limbs[pos] = t & 65535
            carry = t >> 16
            j += 1
        }
        let mutable pos = i + 4
        while carry > 0 and pos < 8 {
            let t = limbs[pos] + carry
            limbs[pos] = t & 65535
            carry = t >> 16
            pos += 1
        }
        i += 1
    }
    let low = bits_internal_join4(limbs[0], limbs[1], limbs[2], limbs[3])
    let high = bits_internal_join4(limbs[4], limbs[5], limbs[6], limbs[7])
    return (low, high)
}

function bits_internal_uint_ge(a: integer, b: integer) -> boolean {
    if a < 0 and b >= 0 then { return true }
    if a >= 0 and b < 0 then { return false }
    return a >= b
}

function bits_internal_div_width(a: integer, b: integer, width: integer) -> (integer, integer) {
    if width == 32 then {
        let x = a & 4294967295
        let y = b & 4294967295
        if y == 0 then { return (0, 0) }
        return (x / y, x % y)
    }
    if b == 0 then { return (0, 0) }
    let mutable quotient = 0
    let mutable rem = 0
    let mutable i = 63
    while i >= 0 {
        let bit = (a >> i) & 1
        rem = (rem << 1) | bit
        if bits_internal_uint_ge(rem, b) then {
            let (next_rem, _borrow) = bits_internal_sub64(rem, b)
            rem = next_rem
            quotient = (quotient << 1) | 1
        } else {
            quotient = quotient << 1
        }
        i -= 1
    }
    return (quotient, rem)
}

function bits_leading_zeros(value: integer) -> integer {
    return bits_internal_lz64(value)
}

function bits_trailing_zeros(value: integer) -> integer {
    return bits_internal_tz64(value)
}

function bits_count_ones(value: integer) -> integer {
    return bits_internal_pop64(value)
}

function bits_count_zeros(value: integer) -> integer {
    return 64 - bits_internal_pop64(value)
}

function bits_bit_width(value: integer) -> integer {
    return bits_internal_bw64(value)
}

function bits_has_single_bit(value: integer) -> boolean {
    if value == 0 then { return false }
    let (prev, _borrow) = bits_internal_sub64(value, 1)
    return (value & prev) == 0
}

function bits_internal_neg_sign_bit() -> integer {
    // 1 << 63 produces the signed bit pattern -9223372036854775808.
    return 1 << 63
}

// bit_floor for unsigned bit patterns: highest power of two <= the bit
// pattern, or 0 for zero.  Negative patterns have their top bit set, so the
// floor is the sign bit (INTEGER_MIN).
function bits_bit_floor(value: integer) -> integer {
    if value == 0 then { return 0 }
    if value < 0 then { return bits_internal_neg_sign_bit() }
    let bw = bits_internal_bw64(value)
    if bw >= 64 then { return bits_internal_neg_sign_bit() }
    return 1 << (bw - 1)
}

// bit_ceil mirrors the runtime's 64-bit wrapping semantics: zero and one map
// to themselves, negative bit patterns wrap to 0, shifts of 63 produce the
// sign bit, and shifts of 64 wrap to 0.
function bits_bit_ceil(value: integer) -> integer {
    if value <= 1 then { return 1 }
    if value < 0 then { return 1 }
    let sh = bits_internal_bw64(value - 1)
    if sh >= 64 then { return 0 }
    if sh == 63 then { return bits_internal_neg_sign_bit() }
    return 1 << sh
}

function bits_rotate_left(value: integer, count: integer) -> integer {
    return bits_internal_rotl(value, count)
}

function bits_rotate_right(value: integer, count: integer) -> integer {
    return bits_internal_rotr(value, count)
}

function bits_reverse_bits(value: integer) -> integer {
    return bits_internal_reverse_bits64(value)
}

function bits_reverse_bytes(value: integer) -> integer {
    return bits_internal_reverse_bytes64(value)
}

function bits_first_leading_zero(value: integer) -> integer {
    return bits_internal_first_leading_zero64(value)
}

function bits_first_leading_one(value: integer) -> integer {
    return bits_internal_first_leading_one64(value)
}

function bits_first_trailing_zero(value: integer) -> integer {
    return bits_internal_first_trailing_zero64(value)
}

function bits_first_trailing_one(value: integer) -> integer {
    return bits_internal_first_trailing_one64(value)
}

function bits_leading_ones(value: integer) -> integer {
    return 64 - bits_internal_lz64(value ^ -1)
}

function bits_trailing_ones(value: integer) -> integer {
    return bits_internal_tz64(value ^ -1)
}

function bits_leading_zeros_width(value: integer, width: integer) -> integer {
    return bits_internal_lz_width(value, width)
}

function bits_trailing_zeros_width(value: integer, width: integer) -> integer {
    return bits_internal_tz_width(value, width)
}

function bits_count_ones_width(value: integer, width: integer) -> integer {
    return bits_internal_pop_width(value, width)
}

function bits_bit_width_width(value: integer, width: integer) -> integer {
    return bits_internal_bw_width(value, width)
}

function bits_leading_zeros_u8(value: integer) -> integer {
    return bits_internal_lz_width(value, 8)
}

function bits_leading_zeros_u16(value: integer) -> integer {
    return bits_internal_lz_width(value, 16)
}

function bits_leading_zeros_u32(value: integer) -> integer {
    return bits_internal_lz_width(value, 32)
}

function bits_trailing_zeros_u8(value: integer) -> integer {
    return bits_internal_tz_width(value, 8)
}

function bits_trailing_zeros_u16(value: integer) -> integer {
    return bits_internal_tz_width(value, 16)
}

function bits_trailing_zeros_u32(value: integer) -> integer {
    return bits_internal_tz_width(value, 32)
}

function bits_count_ones_u8(value: integer) -> integer {
    return bits_internal_pop_width(value, 8)
}

function bits_count_ones_u16(value: integer) -> integer {
    return bits_internal_pop_width(value, 16)
}

function bits_count_ones_u32(value: integer) -> integer {
    return bits_internal_pop_width(value, 32)
}

function bits_bit_width_u8(value: integer) -> integer {
    return bits_internal_bw_width(value, 8)
}

function bits_bit_width_u16(value: integer) -> integer {
    return bits_internal_bw_width(value, 16)
}

function bits_bit_width_u32(value: integer) -> integer {
    return bits_internal_bw_width(value, 32)
}

function bits_rotate_left_u8(value: integer, count: integer) -> integer {
    let v = value & 255
    let r = ((count % 8) + 8) % 8
    return ((v << r) | (v >> (8 - r))) & 255
}

function bits_rotate_left_u16(value: integer, count: integer) -> integer {
    let v = value & 65535
    let r = ((count % 16) + 16) % 16
    return ((v << r) | (v >> (16 - r))) & 65535
}

function bits_rotate_left_u32(value: integer, count: integer) -> integer {
    let v = value & 4294967295
    let r = ((count % 32) + 32) % 32
    return ((v << r) | (v >> (32 - r))) & 4294967295
}

function bits_rotate_right_u8(value: integer, count: integer) -> integer {
    let v = value & 255
    let r = ((count % 8) + 8) % 8
    return ((v >> r) | (v << (8 - r))) & 255
}

function bits_rotate_right_u16(value: integer, count: integer) -> integer {
    let v = value & 65535
    let r = ((count % 16) + 16) % 16
    return ((v >> r) | (v << (16 - r))) & 65535
}

function bits_rotate_right_u32(value: integer, count: integer) -> integer {
    let v = value & 4294967295
    let r = ((count % 32) + 32) % 32
    return ((v >> r) | (v << (32 - r))) & 4294967295
}

function bits_reverse_u8(value: integer) -> integer {
    let v = value & 255
    let mutable r = 0
    let mutable vv = v
    let mutable i = 0
    while i < 8 {
        r = (r << 1) | (vv & 1)
        vv = vv >> 1
        i += 1
    }
    return r & 255
}

function bits_reverse_u16(value: integer) -> integer {
    let v = value & 65535
    let mutable r = 0
    let mutable vv = v
    let mutable i = 0
    while i < 16 {
        r = (r << 1) | (vv & 1)
        vv = vv >> 1
        i += 1
    }
    return r & 65535
}

function bits_reverse_u32(value: integer) -> integer {
    let v = value & 4294967295
    let mutable r = 0
    let mutable vv = v
    let mutable i = 0
    while i < 32 {
        r = (r << 1) | (vv & 1)
        vv = vv >> 1
        i += 1
    }
    return r & 4294967295
}

function bits_reverse_bytes_u16(value: integer) -> integer {
    let v = value & 65535
    return ((v & 255) << 8) | ((v >> 8) & 255)
}

function bits_reverse_bytes_u32(value: integer) -> integer {
    let v = value & 4294967295
    return ((v & 255) << 24) | (((v >> 8) & 255) << 16) | (((v >> 16) & 255) << 8) | ((v >> 24) & 255)
}

function bits_add(a: integer, b: integer) -> (integer, integer) {
    return bits_internal_add_width(a, b, 64)
}

function bits_sub(a: integer, b: integer) -> (integer, integer) {
    return bits_internal_sub_width(a, b, 64)
}

function bits_mul(a: integer, b: integer) -> (integer, integer) {
    return bits_internal_mul_width(a, b, 64)
}

function bits_div(a: integer, b: integer) -> (integer, integer) {
    return bits_internal_div_width(a, b, 64)
}

function bits_rem(a: integer, b: integer) -> integer {
    let (quotient, remainder) = bits_internal_div_width(a, b, 64)
    return remainder
}

function bits_add32(a: integer, b: integer) -> (integer, integer) {
    return bits_internal_add_width(a, b, 32)
}

function bits_sub32(a: integer, b: integer) -> (integer, integer) {
    return bits_internal_sub_width(a, b, 32)
}

function bits_mul32(a: integer, b: integer) -> (integer, integer) {
    return bits_internal_mul_width(a, b, 32)
}

function bits_div32(a: integer, b: integer) -> (integer, integer) {
    return bits_internal_div_width(a, b, 32)
}

function bits_rem32(a: integer, b: integer) -> integer {
    let (quotient, remainder) = bits_internal_div_width(a, b, 32)
    return remainder
}

function bits_len(value: integer) -> integer {
    return bits_bit_width(value)
}

function bits_len_base(value: integer, width: integer) -> integer {
    return bits_bit_width_width(value, width)
}

function bits_is_power_of_two(value: integer) -> boolean {
    if value <= 0 then { return false }
    return (value & (value - 1)) == 0
}

function bits_next_power_of_two(value: integer) -> integer {
    if value <= 1 then { return 1 }
    return bits_bit_ceil(value)
}

function bits_swap_bytes(value: integer) -> integer {
    return bits_internal_reverse_bytes64(value)
}

function bits_count_zeros_width(value: integer, width: integer) -> integer {
    return width - bits_internal_pop_width(value, width)
}

function bits_rotate_right_u64(value: integer, count: integer) -> integer {
    return bits_internal_rotr(value, count)
}

function bits_rotate_left_u64(value: integer, count: integer) -> integer {
    return bits_internal_rotl(value, count)
}

function bits_reverse_u64(value: integer) -> integer {
    return bits_internal_reverse_bits64(value)
}

function bits_reverse_bytes_u64(value: integer) -> integer {
    return bits_internal_reverse_bytes64(value)
}

function bits_leading_zeros_u64(value: integer) -> integer {
    return bits_internal_lz64(value)
}

function bits_trailing_zeros_u64(value: integer) -> integer {
    return bits_internal_tz64(value)
}

function bits_count_ones_u64(value: integer) -> integer {
    return bits_internal_pop64(value)
}

function bits_bit_width_u64(value: integer) -> integer {
    return bits_internal_bw64(value)
}

// ceil(a / b) without intermediate overflow; truncating division matches the
// C/Rust integer division convention (the quotient is rounded toward zero and
// then adjusted toward +infinity when the division is not exact).
function bits_div_ceil(a: integer, b: integer) -> integer {
    if b == 0 then { errors.panic("bits.div_ceil: divisor must not be zero") }
    if a == -9223372036854775807 - 1 and b == -1 then { errors.panic("bits.div_ceil: result overflows integer") }
    let q = a / b
    let r = a % b
    if r != 0 and ((r < 0) == (b < 0)) then {
        return q + 1
    }
    return q
}

// Smallest multiple of |factor| that is >= value (Rust next_multiple_of).  A
// value already divisible by factor returns value itself; negative values
// round upward toward positive infinity (for example -7 with factor 3 is -6).
function bits_next_multiple_of(value: integer, factor: integer) -> integer {
    if factor == 0 then { errors.panic("bits.next_multiple_of: factor must not be zero") }
    let mutable magnitude = factor
    if magnitude < 0 then {
        if magnitude == -9223372036854775807 - 1 then {
            errors.panic("bits.next_multiple_of: result overflows integer")
        }
        magnitude = -magnitude
    }
    let r = value % magnitude
    if r == 0 then { return value }
    if r > 0 then {
        return value + (magnitude - r)
    }
    return value - r
}

// Overflow-safe average rounded toward negative infinity, computed as
// (a & b) + ((a ^ b) >> 1) in two's-complement arithmetic.  This avoids the
// overflow of (a + b) / 2 at the extreme boundaries of the 64-bit range.
function bits_midpoint(a: integer, b: integer) -> integer {
    return (a & b) + ((a ^ b) >> 1)
}

// Absolute difference as an unsigned bit pattern (Rust u64 values for the
// magnitude difference; wrapping subtraction preserves the full 64-bit
// difference when it exceeds INTEGER_MAX).
function bits_abs_diff(a: integer, b: integer) -> integer {
    if a >= b then {
        let (diff, _borrow) = bits_internal_sub64(a, b)
        return diff
    }
    let (diff, _borrow) = bits_internal_sub64(b, a)
    return diff
}

function bits_is_multiple_of(value: integer, factor: integer) -> boolean {
    if factor == 0 then { return value == 0 }
    return value % factor == 0
}

// Width-specific and complementary bit operations.

function bits_popcount(value: integer) -> integer {
    return bits_internal_pop64(value)
}

function bits_popcount_u8(value: integer) -> integer {
    return bits_internal_pop_width(value, 8)
}

function bits_popcount_u16(value: integer) -> integer {
    return bits_internal_pop_width(value, 16)
}

function bits_popcount_u32(value: integer) -> integer {
    return bits_internal_pop_width(value, 32)
}

function bits_popcount_u64(value: integer) -> integer {
    return bits_internal_pop64(value)
}

function bits_count_zeros_u8(value: integer) -> integer {
    return 8 - bits_internal_pop_width(value, 8)
}

function bits_count_zeros_u16(value: integer) -> integer {
    return 16 - bits_internal_pop_width(value, 16)
}

function bits_count_zeros_u32(value: integer) -> integer {
    return 32 - bits_internal_pop_width(value, 32)
}

function bits_count_zeros_u64(value: integer) -> integer {
    return 64 - bits_internal_pop64(value)
}

function bits_len8(value: integer) -> integer {
    return bits_internal_bw_width(value, 8)
}

function bits_len16(value: integer) -> integer {
    return bits_internal_bw_width(value, 16)
}

function bits_len32(value: integer) -> integer {
    return bits_internal_bw_width(value, 32)
}

function bits_len64(value: integer) -> integer {
    return bits_internal_bw64(value)
}

function bits_mask(width: integer) -> integer {
    if width <= 0 then {
        return 0
    }
    if width >= 64 then {
        return -1
    }
    if width == 63 then {
        return 9223372036854775807
    }
    return (1 << width) - 1
}

function bits_has_single_bit_width(value: integer, width: integer) -> boolean {
    return bits_internal_pop_width(value, width) == 1
}

function bits_has_single_bit_u8(value: integer) -> boolean {
    return bits_has_single_bit_width(value, 8)
}

function bits_has_single_bit_u16(value: integer) -> boolean {
    return bits_has_single_bit_width(value, 16)
}

function bits_has_single_bit_u32(value: integer) -> boolean {
    return bits_has_single_bit_width(value, 32)
}

function bits_has_single_bit_u64(value: integer) -> boolean {
    return bits_has_single_bit_width(value, 64)
}

function bits_is_power_of_two_u8(value: integer) -> boolean {
    return bits_has_single_bit_width(value, 8)
}

function bits_is_power_of_two_u16(value: integer) -> boolean {
    return bits_has_single_bit_width(value, 16)
}

function bits_is_power_of_two_u32(value: integer) -> boolean {
    return bits_has_single_bit_width(value, 32)
}

function bits_is_power_of_two_u64(value: integer) -> boolean {
    return bits_has_single_bit_width(value, 64)
}

function bits_leading_ones_width(value: integer, width: integer) -> integer {
    return bits_internal_lz_width(value ^ -1, width)
}

function bits_trailing_ones_width(value: integer, width: integer) -> integer {
    return bits_internal_tz_width(value ^ -1, width)
}

function bits_leading_ones_u8(value: integer) -> integer {
    return bits_leading_ones_width(value, 8)
}

function bits_leading_ones_u16(value: integer) -> integer {
    return bits_leading_ones_width(value, 16)
}

function bits_leading_ones_u32(value: integer) -> integer {
    return bits_leading_ones_width(value, 32)
}

function bits_leading_ones_u64(value: integer) -> integer {
    return bits_leading_ones_width(value, 64)
}

function bits_trailing_ones_u8(value: integer) -> integer {
    return bits_trailing_ones_width(value, 8)
}

function bits_trailing_ones_u16(value: integer) -> integer {
    return bits_trailing_ones_width(value, 16)
}

function bits_trailing_ones_u32(value: integer) -> integer {
    return bits_trailing_ones_width(value, 32)
}

function bits_trailing_ones_u64(value: integer) -> integer {
    return bits_trailing_ones_width(value, 64)
}

function bits_reverse_bytes_u8(value: integer) -> integer {
    return value & 255
}

function bits_swap_bytes_u8(value: integer) -> integer {
    return value & 255
}

function bits_swap_bytes_u16(value: integer) -> integer {
    return bits_reverse_bytes_u16(value)
}

function bits_swap_bytes_u32(value: integer) -> integer {
    return bits_reverse_bytes_u32(value)
}

function bits_swap_bytes_u64(value: integer) -> integer {
    return bits_internal_reverse_bytes64(value)
}

function bits_add8(a: integer, b: integer) -> (integer, integer) {
    return bits_internal_add_width(a, b, 8)
}

function bits_sub8(a: integer, b: integer) -> (integer, integer) {
    return bits_internal_sub_width(a, b, 8)
}

function bits_add16(a: integer, b: integer) -> (integer, integer) {
    return bits_internal_add_width(a, b, 16)
}

function bits_sub16(a: integer, b: integer) -> (integer, integer) {
    return bits_internal_sub_width(a, b, 16)
}

// Widening 8-bit and 16-bit products: returns (low bits, high bits).
function bits_mul8(a: integer, b: integer) -> (integer, integer) {
    let product = (a & 255) * (b & 255)
    return (product & 255, (product >> 8) & 255)
}

function bits_mul16(a: integer, b: integer) -> (integer, integer) {
    let product = (a & 65535) * (b & 65535)
    return (product & 65535, (product >> 16) & 65535)
}

// Width-aware stdc_first_* operations: positions are 1-based from the named
// end (most significant for leading, least significant for trailing), and 0
// is returned when no bit of the requested value exists within the width.
function bits_first_leading_one_width(value: integer, width: integer) -> integer {
    let masked = value & bits_mask(width)
    if masked == 0 then {
        return 0
    }
    let mutable position = 0
    while position < width {
        let shift = width - 1 - position
        if ((masked >> shift) & 1) == 1 then {
            return position + 1
        }
        position += 1
    }
    return 0
}

function bits_first_leading_zero_width(value: integer, width: integer) -> integer {
    let mask = bits_mask(width)
    let masked = value & mask
    if masked == mask then {
        return 0
    }
    let mutable position = 0
    while position < width {
        let shift = width - 1 - position
        if ((masked >> shift) & 1) == 0 then {
            return position + 1
        }
        position += 1
    }
    return 0
}

function bits_first_trailing_one_width(value: integer, width: integer) -> integer {
    let masked = value & bits_mask(width)
    if masked == 0 then {
        return 0
    }
    let mutable position = 0
    while position < width {
        if ((masked >> position) & 1) == 1 then {
            return position + 1
        }
        position += 1
    }
    return 0
}

function bits_first_trailing_zero_width(value: integer, width: integer) -> integer {
    let mask = bits_mask(width)
    let masked = value & mask
    if masked == mask then {
        return 0
    }
    let mutable position = 0
    while position < width {
        if ((masked >> position) & 1) == 0 then {
            return position + 1
        }
        position += 1
    }
    return 0
}

function bits_first_leading_one_u8(value: integer) -> integer {
    return bits_first_leading_one_width(value, 8)
}

function bits_first_leading_one_u16(value: integer) -> integer {
    return bits_first_leading_one_width(value, 16)
}

function bits_first_leading_one_u32(value: integer) -> integer {
    return bits_first_leading_one_width(value, 32)
}

function bits_first_leading_one_u64(value: integer) -> integer {
    return bits_first_leading_one_width(value, 64)
}

function bits_first_leading_zero_u8(value: integer) -> integer {
    return bits_first_leading_zero_width(value, 8)
}

function bits_first_leading_zero_u16(value: integer) -> integer {
    return bits_first_leading_zero_width(value, 16)
}

function bits_first_leading_zero_u32(value: integer) -> integer {
    return bits_first_leading_zero_width(value, 32)
}

function bits_first_leading_zero_u64(value: integer) -> integer {
    return bits_first_leading_zero_width(value, 64)
}

function bits_first_trailing_one_u8(value: integer) -> integer {
    return bits_first_trailing_one_width(value, 8)
}

function bits_first_trailing_one_u16(value: integer) -> integer {
    return bits_first_trailing_one_width(value, 16)
}

function bits_first_trailing_one_u32(value: integer) -> integer {
    return bits_first_trailing_one_width(value, 32)
}

function bits_first_trailing_one_u64(value: integer) -> integer {
    return bits_first_trailing_one_width(value, 64)
}

function bits_first_trailing_zero_u8(value: integer) -> integer {
    return bits_first_trailing_zero_width(value, 8)
}

function bits_first_trailing_zero_u16(value: integer) -> integer {
    return bits_first_trailing_zero_width(value, 16)
}

function bits_first_trailing_zero_u32(value: integer) -> integer {
    return bits_first_trailing_zero_width(value, 32)
}

function bits_first_trailing_zero_u64(value: integer) -> integer {
    return bits_first_trailing_zero_width(value, 64)
}
