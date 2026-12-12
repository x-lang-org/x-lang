module std.math.bits

// Package bits implements bit counting and manipulation functions for 64-bit
// unsigned integers, following math/bits from the Go standard library.
//
// Source: golang/go @ 24e8bc0b481ecbe03dd253834fb1621796b4ce0c
//         src/math/bits/bits.go
// API map:
//   UintSize                              -> bits.UintSize (64)
//   LeadingZeros / LeadingZeros8/16/32/64 -> bits.leading_zeros / _8 / _16 / _32 / _64
//   TrailingZeros / ...8/16/32/64         -> bits.trailing_zeros / _8 / _16 / _32 / _64
//   OnesCount / ...8/16/32/64             -> bits.ones_count / _8 / _16 / _32 / _64
//   RotateLeft / ...8/16/32/64            -> bits.rotate_left / _8 / _16 / _32 / _64
//   Reverse / ...8/16/32/64               -> bits.reverse / _8 / _16 / _32 / _64
//   ReverseBytes / ...16/32/64            -> bits.reverse_bytes / _16 / _32 / _64
//   Len / Len8/16/32/64                   -> bits.len / _8 / _16 / _32 / _64
//   Add / Add32 / Add64                   -> bits.add / _32 / _64   (bits_AddResult)
//   Sub / Sub32 / Sub64                   -> bits.sub / _32 / _64   (bits_AddResult)
//   Mul / Mul32 / Mul64                   -> bits.mul / _32 / _64   (bits_AddResult)
//   Div / Div32 / Div64                   -> bits.div / _32 / _64   (bits_DivResult)
//   Rem / Rem32 / Rem64                   -> bits.rem / _32 / _64
//   DeBruijn32 / DeBruijn64               -> bits.de_bruijn32 / bits.de_bruijn64
//
// Deviations:
//   * X has one integer type: a 64-bit signed two's-complement value.  The
//     uint8/uint16/uint32 variants take the same `integer` parameter and mask
//     it to their width at the same points where Go's implicit conversions
//     truncate, so their results are the unsigned bit pattern in the low bits.
//   * X's >> is arithmetic and the shift count is not masked; every logical
//     right shift goes through bits_lshr, which clamps the count to [0, 64).
//     Unsigned comparisons (`y <= hi` in Div, `rem >= y` in the division loop)
//     use bits_u_ge, which orders bit patterns by flipping the sign bit, the
//     same trick strconv.x uses.
//   * Go returns (sum, carryOut), (diff, borrowOut), (hi, lo) and (quo, rem)
//     tuples; X has no tuples, so Add/Sub/Mul return bits_AddResult { a, b }
//     (`a` carries the carry/borrow/high word, `b` the sum/difference/low
//     word) and Div returns bits_DivResult { quo, rem, ok }.
//   * Div and Div32/Div64 panic in Go for y == 0 or y <= hi.  This toolchain
//     has no panic, so bits_DivResult.ok is false exactly where Go would
//     panic and quo/rem are 0.  Rem follows Go's contract (it never panics on
//     quotient overflow) but returns 0 instead of panicking for y == 0.
//   * Div64 is Go's 128/64 long division written as the equivalent restoring
//     shift-and-subtract loop rather than the two-digit un32/un21 form; the
//     quotient and remainder are identical.  Rem64 uses the same loop, since
//     it yields the correct remainder even when the quotient would overflow.
//   * The byte tables Go generates (pop8tab, ntz8tab, len8tab, rev8tab) are
//     not transcribed; the same values are computed by fixed small loops in
//     bits_pop8 / bits_ntz8 / bits_len8 / bits_rev8.  The 16/32/64-bit entry
//     points are byte-wise folds over those, so no SWAR constants are needed
//     and no table lookup can misbehave on a masked index.
//   * DeBruijn32 and DeBruijn64 are exported (Go has DeBruijn64 only, via
//     export_test.go); both constants are kept for parity with the Go source.

/// UintSize is the size of a uint in bits.
export const bits_UintSize: integer = 64

const bits_de_bruijn32: integer = 0x077CB531
const bits_de_bruijn64: integer = 0x03F79D71B4CA8B09

// The sign bit as a signed integer; xor converts signed order to unsigned.
const bits_min_int: integer = (0 - 9223372036854775807) - 1

const bits_mask32: integer = 4294967295

// ---- result classes -------------------------------------------------------

/// The pair returned by Add, Sub and Mul: (carry/borrow/hi, sum/diff/lo).
export class bits_AddResult {
    /// Carry-out, borrow-out, or the high word of the product.
    public let mutable a: integer
    /// Sum, difference, or the low word of the product.
    public let mutable b: integer
    public new(x: integer, y: integer) {
        this.a = x
        this.b = y
    }
}

/// The pair returned by Div, plus the panic-free status flag.
export class bits_DivResult {
    public let mutable quo: integer
    public let mutable rem: integer
    /// False exactly where Go's Div panics (y == 0 or y <= hi).
    public let mutable ok: boolean
    public new(q: integer, r: integer, valid: boolean) {
        this.quo = q
        this.rem = r
        this.ok = valid
    }
}

// ---- helpers --------------------------------------------------------------

// Takes the low n bits of x (n <= 63); the result is the unsigned pattern.
function bits_mask(x: integer, n: integer) -> integer {
    if n >= 64 {
        return x
    }
    return x & ((1 << n) - 1)
}

// Logical right shift of a 64-bit pattern; X's >> is arithmetic.
function bits_lshr(u: integer, k: integer) -> integer {
    if k <= 0 {
        return u
    }
    if k >= 64 {
        return 0
    }
    return (u >> k) & ((1 << (64 - k)) - 1)
}

// Unsigned a >= b on 64-bit bit patterns.
function bits_u_ge(a: integer, b: integer) -> boolean {
    return (a ^ bits_min_int) >= (b ^ bits_min_int)
}

function bits_u_lt(a: integer, b: integer) -> boolean {
    return (a ^ bits_min_int) < (b ^ bits_min_int)
}

// popcount of one byte.
function bits_pop8(x: integer) -> integer {
    let v = x & 255
    let n = 0
    while v != 0 {
        n = n + (v & 1)
        v = bits_lshr(v, 1)
    }
    return n
}

// Trailing zeros of one byte; 8 for a zero byte.
function bits_ntz8(x: integer) -> integer {
    let v = x & 255
    if v == 0 {
        return 8
    }
    let n = 0
    while (v & 1) == 0 {
        v = bits_lshr(v, 1)
        n = n + 1
    }
    return n
}

// Bit length of one byte; 0 for a zero byte.
function bits_len8(x: integer) -> integer {
    let v = x & 255
    let n = 0
    while v != 0 {
        v = bits_lshr(v, 1)
        n = n + 1
    }
    return n
}

// Bit reversal of one byte.
function bits_rev8(x: integer) -> integer {
    let v = x & 255
    let r = 0
    let i = 0
    while i < 8 {
        r = (r << 1) | (v & 1)
        v = bits_lshr(v, 1)
        i = i + 1
    }
    return r
}

// One restoring-division step.  The caller keeps rem < b on entry, so
// (rem<<1 | bit) needs 65 bits; the 65th bit is `carry`.
// Returns [new_rem, quotient_bit].
function bits_div_step(rem: integer, bit: integer, b: integer) -> [integer] {
    let out: [integer] = []
    let carry = bits_lshr(rem, 63)
    let r2 = (rem << 1) | bit
    if carry != 0 {
        out.push(r2 - b)
        out.push(1)
        return out
    }
    if bits_u_ge(r2, b) {
        out.push(r2 - b)
        out.push(1)
        return out
    }
    out.push(r2)
    out.push(0)
    return out
}

// Unsigned (hi, lo) / b and (hi, lo) % b for b != 0; the caller guarantees
// hi < b, so the quotient fits in 64 bits.  Returns [quo, rem].
function bits_divmod_u(hi: integer, lo: integer, b: integer) -> [integer] {
    let out: [integer] = []
    let rem = hi
    let quo = 0
    let i = 63
    while i >= 0 {
        let step = bits_div_step(rem, bits_lshr(lo, i) & 1, b)
        rem = step[0]
        quo = (quo << 1) | step[1]
        i = i - 1
    }
    out.push(quo)
    out.push(rem)
    return out
}

// Unsigned (hi, lo) % b for b != 0, without requiring hi < b.
function bits_umod_u(hi: integer, lo: integer, b: integer) -> integer {
    let rem = 0
    let i = 63
    while i >= 0 {
        let step = bits_div_step(rem, bits_lshr(hi, i) & 1, b)
        rem = step[0]
        i = i - 1
    }
    i = 63
    while i >= 0 {
        let step = bits_div_step(rem, bits_lshr(lo, i) & 1, b)
        rem = step[0]
        i = i - 1
    }
    return rem
}

// ---- LeadingZeros ---------------------------------------------------------

export function bits_leading_zeros(x: integer) -> integer {
    return 64 - bits_len_64(x)
}

export function bits_leading_zeros_8(x: integer) -> integer {
    return 8 - bits_len_8(x)
}

export function bits_leading_zeros_16(x: integer) -> integer {
    return 16 - bits_len_16(x)
}

export function bits_leading_zeros_32(x: integer) -> integer {
    return 32 - bits_len_32(x)
}

export function bits_leading_zeros_64(x: integer) -> integer {
    return 64 - bits_len_64(x)
}

// ---- TrailingZeros --------------------------------------------------------

export function bits_trailing_zeros(x: integer) -> integer {
    return bits_trailing_zeros_64(x)
}

export function bits_trailing_zeros_8(x: integer) -> integer {
    return bits_ntz8(x)
}

export function bits_trailing_zeros_16(x: integer) -> integer {
    let v = bits_mask(x, 16)
    if v == 0 {
        return 16
    }
    let i = 0
    while i < 2 {
        let byte = bits_lshr(v, i * 8) & 255
        if byte != 0 {
            return i * 8 + bits_ntz8(byte)
        }
        i = i + 1
    }
    return 16
}

export function bits_trailing_zeros_32(x: integer) -> integer {
    let v = bits_mask(x, 32)
    if v == 0 {
        return 32
    }
    let i = 0
    while i < 4 {
        let byte = bits_lshr(v, i * 8) & 255
        if byte != 0 {
            return i * 8 + bits_ntz8(byte)
        }
        i = i + 1
    }
    return 32
}

export function bits_trailing_zeros_64(x: integer) -> integer {
    if x == 0 {
        return 64
    }
    let i = 0
    while i < 8 {
        let byte = bits_lshr(x, i * 8) & 255
        if byte != 0 {
            return i * 8 + bits_ntz8(byte)
        }
        i = i + 1
    }
    return 64
}

// ---- OnesCount ------------------------------------------------------------

export function bits_ones_count(x: integer) -> integer {
    return bits_ones_count_64(x)
}

export function bits_ones_count_8(x: integer) -> integer {
    return bits_pop8(x)
}

export function bits_ones_count_16(x: integer) -> integer {
    let v = bits_mask(x, 16)
    return bits_pop8(v) + bits_pop8(bits_lshr(v, 8))
}

export function bits_ones_count_32(x: integer) -> integer {
    let v = bits_mask(x, 32)
    let n = 0
    let i = 0
    while i < 4 {
        n = n + bits_pop8(bits_lshr(v, i * 8))
        i = i + 1
    }
    return n
}

export function bits_ones_count_64(x: integer) -> integer {
    let n = 0
    let i = 0
    while i < 8 {
        n = n + bits_pop8(bits_lshr(x, i * 8))
        i = i + 1
    }
    return n
}

// ---- RotateLeft -----------------------------------------------------------

export function bits_rotate_left(x: integer, k: integer) -> integer {
    return bits_rotate_left_64(x, k)
}

export function bits_rotate_left_8(x: integer, k: integer) -> integer {
    let s = k & 7
    let v = bits_mask(x, 8)
    if s == 0 {
        return v
    }
    return bits_mask((v << s) | bits_lshr(v, 8 - s), 8)
}

export function bits_rotate_left_16(x: integer, k: integer) -> integer {
    let s = k & 15
    let v = bits_mask(x, 16)
    if s == 0 {
        return v
    }
    return bits_mask((v << s) | bits_lshr(v, 16 - s), 16)
}

export function bits_rotate_left_32(x: integer, k: integer) -> integer {
    let s = k & 31
    let v = bits_mask(x, 32)
    if s == 0 {
        return v
    }
    return bits_mask((v << s) | bits_lshr(v, 32 - s), 32)
}

export function bits_rotate_left_64(x: integer, k: integer) -> integer {
    let s = k & 63
    if s == 0 {
        return x
    }
    return (x << s) | bits_lshr(x, 64 - s)
}

// ---- Reverse --------------------------------------------------------------

export function bits_reverse(x: integer) -> integer {
    return bits_reverse_64(x)
}

export function bits_reverse_8(x: integer) -> integer {
    return bits_rev8(x)
}

export function bits_reverse_16(x: integer) -> integer {
    let v = bits_mask(x, 16)
    return (bits_rev8(v) << 8) | bits_rev8(bits_lshr(v, 8))
}

export function bits_reverse_32(x: integer) -> integer {
    let v = bits_mask(x, 32)
    let r = 0
    let i = 0
    while i < 4 {
        r = (r << 8) | bits_rev8(bits_lshr(v, i * 8))
        i = i + 1
    }
    return r
}

export function bits_reverse_64(x: integer) -> integer {
    let r = 0
    let i = 0
    while i < 8 {
        r = (r << 8) | bits_rev8(bits_lshr(x, i * 8))
        i = i + 1
    }
    return r
}

// ---- ReverseBytes ---------------------------------------------------------

export function bits_reverse_bytes(x: integer) -> integer {
    return bits_reverse_bytes_64(x)
}

export function bits_reverse_bytes_16(x: integer) -> integer {
    let v = bits_mask(x, 16)
    return bits_mask((v << 8) | bits_lshr(v, 8), 16)
}

export function bits_reverse_bytes_32(x: integer) -> integer {
    let v = bits_mask(x, 32)
    let r = 0
    let i = 0
    while i < 4 {
        r = (r << 8) | (bits_lshr(v, i * 8) & 255)
        i = i + 1
    }
    return r
}

export function bits_reverse_bytes_64(x: integer) -> integer {
    let r = 0
    let i = 0
    while i < 8 {
        r = (r << 8) | (bits_lshr(x, i * 8) & 255)
        i = i + 1
    }
    return r
}

// ---- Len ------------------------------------------------------------------

export function bits_len(x: integer) -> integer {
    return bits_len_64(x)
}

export function bits_len_8(x: integer) -> integer {
    return bits_len8(x)
}

export function bits_len_16(x: integer) -> integer {
    let v = bits_mask(x, 16)
    if v >= 256 {
        return 8 + bits_len8(bits_lshr(v, 8))
    }
    return bits_len8(v)
}

export function bits_len_32(x: integer) -> integer {
    let v = bits_mask(x, 32)
    if v >= 65536 {
        return 16 + bits_len_16(bits_lshr(v, 16))
    }
    return bits_len_16(v)
}

export function bits_len_64(x: integer) -> integer {
    if x < 0 {
        // The sign bit is set: the unsigned pattern needs all 64 bits.
        return 64
    }
    let v = x
    if v >= 4294967296 {
        return 32 + bits_len_32(bits_lshr(v, 32))
    }
    return bits_len_32(v)
}

// ---- Add with carry -------------------------------------------------------

export function bits_add(x: integer, y: integer, carry: integer) -> bits_AddResult {
    return bits_add_64(x, y, carry)
}

export function bits_add_32(x: integer, y: integer, carry: integer) -> bits_AddResult {
    let s = bits_mask(x, 32) + bits_mask(y, 32) + bits_mask(carry, 32)
    return bits_AddResult(bits_mask(bits_lshr(s, 32), 32), bits_mask(s, 32))
}

export function bits_add_64(x: integer, y: integer, carry: integer) -> bits_AddResult {
    let sum = x + y + carry
    // Carry-out: both top bits set, or one set and a carry came in.
    let c = (x & y) | ((x | y) & ~sum)
    return bits_AddResult(bits_lshr(c, 63) & 1, sum)
}

// ---- Subtract with borrow -------------------------------------------------

export function bits_sub(x: integer, y: integer, borrow: integer) -> bits_AddResult {
    return bits_sub_64(x, y, borrow)
}

export function bits_sub_32(x: integer, y: integer, borrow: integer) -> bits_AddResult {
    let xm = bits_mask(x, 32)
    let ym = bits_mask(y, 32)
    let bm = bits_mask(borrow, 32)
    let diff = bits_mask(xm - ym - bm, 32)
    let b = (~xm & ym) | (~(xm ^ ym) & diff)
    return bits_AddResult(bits_lshr(b, 31) & 1, diff)
}

export function bits_sub_64(x: integer, y: integer, borrow: integer) -> bits_AddResult {
    let diff = x - y - borrow
    // Borrow-out: top bit of y set and top bit of x not set, or equal top
    // bits with a borrow from below.
    let b = (~x & y) | (~(x ^ y) & diff)
    return bits_AddResult(bits_lshr(b, 63) & 1, diff)
}

// ---- Mul (full width) -----------------------------------------------------

export function bits_mul(x: integer, y: integer) -> bits_AddResult {
    return bits_mul_64(x, y)
}

export function bits_mul_32(x: integer, y: integer) -> bits_AddResult {
    let tmp = bits_mask(x, 32) * bits_mask(y, 32)
    return bits_AddResult(bits_mask(bits_lshr(tmp, 32), 32), bits_mask(tmp, 32))
}

export function bits_mul_64(x: integer, y: integer) -> bits_AddResult {
    let x0 = x & bits_mask32
    let x1 = bits_lshr(x, 32)
    let y0 = y & bits_mask32
    let y1 = bits_lshr(y, 32)
    let w0 = x0 * y0
    let t = x1 * y0 + bits_lshr(w0, 32)
    let w1 = (t & bits_mask32) + x0 * y1
    let w2 = bits_lshr(t, 32)
    let hi = x1 * y1 + w2 + bits_lshr(w1, 32)
    return bits_AddResult(hi, x * y)
}

// ---- Div ------------------------------------------------------------------

export function bits_div(hi: integer, lo: integer, y: integer) -> bits_DivResult {
    return bits_div_64(hi, lo, y)
}

export function bits_div_32(hi: integer, lo: integer, y: integer) -> bits_DivResult {
    let h = bits_mask(hi, 32)
    let l = bits_mask(lo, 32)
    let d = bits_mask(y, 32)
    if d == 0 {
        return bits_DivResult(0, 0, false)
    }
    if bits_u_ge(h, d) {
        return bits_DivResult(0, 0, false)
    }
    let z = (h << 32) | l
    let qr = bits_divmod_u(0, z, d)
    return bits_DivResult(bits_mask(qr[0], 32), qr[1], true)
}

export function bits_div_64(hi: integer, lo: integer, y: integer) -> bits_DivResult {
    if y == 0 {
        return bits_DivResult(0, 0, false)
    }
    if bits_u_ge(hi, y) {
        return bits_DivResult(0, 0, false)
    }
    let qr = bits_divmod_u(hi, lo, y)
    return bits_DivResult(qr[0], qr[1], true)
}

// ---- Rem ------------------------------------------------------------------

export function bits_rem(hi: integer, lo: integer, y: integer) -> integer {
    return bits_rem_64(hi, lo, y)
}

export function bits_rem_32(hi: integer, lo: integer, y: integer) -> integer {
    let d = bits_mask(y, 32)
    if d == 0 {
        return 0
    }
    let h = bits_mask(hi, 32)
    let l = bits_mask(lo, 32)
    let z = (h << 32) | l
    return bits_umod_u(0, z, d)
}

export function bits_rem_64(hi: integer, lo: integer, y: integer) -> integer {
    if y == 0 {
        return 0
    }
    return bits_umod_u(hi, lo, y)
}
