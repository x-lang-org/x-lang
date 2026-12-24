import bits
import math
import testing
import limits

function check_muldiv(v: integer, m: integer) {
    let (p0, p1) = bits.mul(v, m)
    let (r0, r1) = _runtime_bits_mul_width(v, m, 64)
    testing.equal(p0, r0, "mul64 lo")
    testing.equal(p1, r1, "mul64 hi")
    let (a0, a1) = bits.mul32(v, m)
    let (b0, b1) = _runtime_bits_mul_width(v, m, 32)
    testing.equal(a0, b0, "mul32 lo")
    testing.equal(a1, b1, "mul32 hi")
    let (q0, q1) = bits.div(v, m)
    let (d0, d1) = _runtime_bits_div_width(v, m, 64)
    testing.equal(q0, d0, "div64 q")
    testing.equal(q1, d1, "div64 r")
    let (c0, c1) = bits.div32(v, m)
    let (e0, e1) = _runtime_bits_div_width(v, m, 32)
    testing.equal(c0, e0, "div32 q")
    testing.equal(c1, e1, "div32 r")
}

function main() {
    // bit_ceil/bit_floor contract (std::bit_ceil / unsigned next_power_of_two):
    testing.equal(bits.bit_ceil(0), 1, "ceil 0")
    testing.equal(bits.bit_ceil(1), 1, "ceil 1")
    testing.equal(bits.bit_ceil(2), 2, "ceil 2")
    testing.equal(bits.bit_ceil(3), 4, "ceil 3")
    testing.equal(bits.bit_ceil(5), 8, "ceil 5")
    testing.equal(bits.bit_floor(0), 0, "floor 0")
    testing.equal(bits.bit_floor(1), 1, "floor 1")
    testing.equal(bits.bit_floor(7), 4, "floor 7")
    testing.equal(bits.bit_floor(8), 8, "floor 8")
    testing.equal(bits.next_power_of_two(0), 1, "npot 0")
    testing.equal(bits.next_power_of_two(9), 16, "npot 9")
    let vals = [1, 2, 3, 7, 8, 255, 256, 65535, 65536, 4294967295, 4294967296, limits.INTEGER_MAX, 123456789012345, 0x123456789abcdef, 9223372036854775806]
    let widths = [0, 1, 8, 16, 32, 63, 64, 65, -3]
    let mutable i = 0
    while i < vals.length() {
        let v = vals[i]
        testing.equal(bits.leading_zeros(v), _runtime_bits_leading_zeros(v), "lz")
        testing.equal(bits.trailing_zeros(v), _runtime_bits_trailing_zeros(v), "tz")
        testing.equal(bits.count_ones(v), _runtime_bits_count_ones(v), "pop")
        testing.equal(bits.bit_width(v), _runtime_bits_bit_width(v), "bw")
        testing.equal(bits.has_single_bit(v), _runtime_bits_has_single_bit(v), "has1")
        testing.equal(bits.bit_floor(v), _runtime_bits_bit_floor(v), "floor")
        testing.equal(bits.bit_ceil(v), _runtime_bits_bit_ceil(v), "ceil big")
        testing.equal(bits.rotate_left(v, 7), _runtime_bits_rotate_left(v, 7), "rotl")
        testing.equal(bits.rotate_right(v, 7), _runtime_bits_rotate_right(v, 7), "rotr")
        testing.equal(bits.rotate_left(v, -5), _runtime_bits_rotate_left(v, -5), "rotln")
        testing.equal(bits.rotate_right(v, 100), _runtime_bits_rotate_right(v, 100), "rotrn")
        testing.equal(bits.reverse_bits(v), _runtime_bits_reverse_bits(v), "revb")
        testing.equal(bits.reverse_bytes(v), _runtime_bits_reverse_bytes(v), "revbyte")
        testing.equal(bits.first_leading_zero(v), _runtime_bits_first_leading_zero(v), "flz")
        testing.equal(bits.first_leading_one(v), _runtime_bits_first_leading_one(v), "flo")
        testing.equal(bits.first_trailing_zero(v), _runtime_bits_first_trailing_zero(v), "ftz")
        testing.equal(bits.first_trailing_one(v), _runtime_bits_first_trailing_one(v), "fto")
        testing.equal(bits.leading_ones(v), _runtime_bits_leading_ones(v), "lo")
        testing.equal(bits.trailing_ones(v), _runtime_bits_trailing_ones(v), "to")
        testing.equal(bits.swap_bytes(v), _runtime_bits_reverse_bytes(v), "swap")
        let mutable j = 0
        while j < widths.length() {
            let w = widths[j]
            testing.equal(bits.leading_zeros_width(v, w), _runtime_bits_leading_zeros_width(v, w), "lzw")
            testing.equal(bits.trailing_zeros_width(v, w), _runtime_bits_trailing_zeros_width(v, w), "tzw")
            testing.equal(bits.count_ones_width(v, w), _runtime_bits_count_ones_width(v, w), "popw")
            testing.equal(bits.bit_width_width(v, w), _runtime_bits_bit_width_width(v, w), "bww")
            testing.equal(bits.leading_ones_width(v, w), _runtime_bits_leading_zeros_width(v ^ -1, w), "low")
            testing.equal(bits.trailing_ones_width(v, w), _runtime_bits_trailing_zeros_width(v ^ -1, w), "tow")
            j += 1
        }
        i += 1
    }
    let negs = [-1, -2, limits.INTEGER_MIN, -1234567]
    let mutable n = 0
    while n < negs.length() {
        let v = negs[n]
        testing.equal(bits.leading_zeros(v), _runtime_bits_leading_zeros(v), "neglz")
        testing.equal(bits.trailing_zeros(v), _runtime_bits_trailing_zeros(v), "negtz")
        testing.equal(bits.count_ones(v), _runtime_bits_count_ones(v), "negpop")
        testing.equal(bits.bit_width(v), _runtime_bits_bit_width(v), "negbw")
        testing.equal(bits.bit_floor(v), _runtime_bits_bit_floor(v), "negfloor")
        testing.equal(bits.rotate_left(v, 11), _runtime_bits_rotate_left(v, 11), "negrotl")
        testing.equal(bits.rotate_right(v, 11), _runtime_bits_rotate_right(v, 11), "negrotr")
        testing.equal(bits.reverse_bits(v), _runtime_bits_reverse_bits(v), "negrevb")
        testing.equal(bits.reverse_bytes(v), _runtime_bits_reverse_bytes(v), "negrevbyte")
        testing.equal(bits.swap_bytes(v), _runtime_bits_reverse_bytes(v), "negswap")
        testing.equal(bits.count_ones_width(v, 32), _runtime_bits_count_ones_width(v, 32), "negpopw")
        testing.equal(bits.leading_zeros_width(v, 32), _runtime_bits_leading_zeros_width(v, 32), "neglzw")
        n += 1
    }
    let ws = [1, 1, 2, 2, 7, -7, 255, 65535, 4294967295, 4294967296, limits.INTEGER_MAX, limits.INTEGER_MIN, 0x123456789abcdef]
    let signed = [limits.INTEGER_MAX, limits.INTEGER_MIN, -1, -2, 0, 1, 7, -7, 123456789012345, -98765432109876]
    let mutable a = 0
    while a < signed.length() {
        let v = signed[a]
        let w2 = ws[a % ws.length()]
        let (add0, add1) = bits.add(v, w2)
        let (radd0, radd1) = _runtime_bits_add_width(v, w2, 64)
        testing.equal(add0, radd0, "add")
        testing.equal(add1, radd1, "add carry")
        let (sub0, sub1) = bits.sub(v, w2)
        let (rsub0, rsub1) = _runtime_bits_sub_width(v, w2, 64)
        testing.equal(sub0, rsub0, "sub")
        testing.equal(sub1, rsub1, "sub borrow")
        let (add320, add321) = bits.add32(v, w2)
        let (radd320, radd321) = _runtime_bits_add_width(v, w2, 32)
        testing.equal(add320, radd320, "add32")
        testing.equal(add321, radd321, "add32 carry")
        let (sub320, sub321) = bits.sub32(v, w2)
        let (rsub320, rsub321) = _runtime_bits_sub_width(v, w2, 32)
        testing.equal(sub320, rsub320, "sub32")
        testing.equal(sub321, rsub321, "sub32 borrow")
        let (add80, add81) = bits.add8(v, w2)
        let (radd80, radd81) = _runtime_bits_add_width(v, w2, 8)
        testing.equal(add80, radd80, "add8")
        testing.equal(add81, radd81, "add8 carry")
        let (sub160, sub161) = bits.sub16(v, w2)
        let (rsub160, rsub161) = _runtime_bits_sub_width(v, w2, 16)
        testing.equal(sub160, rsub160, "sub16")
        testing.equal(sub161, rsub161, "sub16 borrow")
        testing.equal(math.wrapping_add(v, w2), _runtime_math_wrapping_add(v, w2), "wadd")
        testing.equal(math.wrapping_sub(v, w2), _runtime_math_wrapping_sub(v, w2), "wsub")
        testing.equal(math.wrapping_mul(v, w2), _runtime_math_wrapping_mul(v, w2), "wmul")
        testing.equal(math.wrapping_negate(v), _runtime_math_wrapping_negate(v), "wneg")
        a += 1
    }
    let ins = [2, 3, 4, 5, 17, 1000003, 2147483647, 4294967296, 123456789012345, limits.INTEGER_MAX]
    let ms = [1, 1, 2, 3, 5, 7, 13, 100, 65537, 3]
    let mutable x = 0
    while x < ins.length() {
        check_muldiv(ins[x], ms[x])
        x += 1
    }
    write_string("bits diff ok\n")
}
