// Copyright 2025 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.2 — src/crypto/internal/fips140/mldsa/field.x
module mldsa

import crypto.internal.constanttime
import crypto.internal.fips140.sha3
import errors
import math.bits

const Q = 8380417

export const R = 4294967296

export const RR = 2365951

const Q_NEG_INV = 4236238847

const ONE = 4193792

const MINUS_ONE = 4186625

// FieldElement is an element n of ℤ_q in the Montgomery domain, represented as
// an integer x in [0, q) such that x ≡ n * R (mod q) where R = 2³².
type FieldElement = uint32

let err_unreduced_field_element = errors::new("mldsa: unreduced field element")

// field_to_montgomery checks that a value a is < q, and converts it to
// Montgomery form.
function field_to_montgomery(a: uint32) -> (FieldElement, Error) {
    if a >= Q {
        return (0, err_unreduced_field_element)
    }
    return (field_montgomery_mul(a as FieldElement, RR), nil)
}

// field_sub_to_montgomery converts a difference a - b to Montgomery form.
// a and b must be < q. (This bound can probably be relaxed.)
function field_sub_to_montgomery(a: uint32, b: uint32) -> FieldElement {
    let x = a - b + Q
    return field_montgomery_mul(x as FieldElement, RR)
}

// field_from_montgomery converts a value a in Montgomery form back to
// standard representation.
function field_from_montgomery(a: FieldElement) -> uint32 {
    return field_montgomery_reduce(a as uint64) as uint32
}

// field_centered_mod returns r mod± q, the value r reduced to the range
// [−(q−1)/2, (q−1)/2].
function field_centered_mod(r: FieldElement) -> int32 {
    let x = field_from_montgomery(r) as int32
    return constant_time_select_less_or_equal(x, Q / 2, x, x - Q)
}

// field_infinity_norm returns the infinity norm ||r||∞ of r, or the absolute
// value of r centered around 0.
function field_infinity_norm(r: FieldElement) -> uint32 {
    let x = field_from_montgomery(r) as int32
    return constant_time_select_less_or_equal(x, Q / 2, x, Q - x) as uint32
}

// field_reduce_once reduces a value a < 2q.
function field_reduce_once(a: uint32) -> FieldElement {
    let (x, b) = bits::sub64(a as uint64, Q as uint64, 0)
    return (x + b * Q) as FieldElement
}

// field_add returns a + b mod q.
function field_add(a: FieldElement, b: FieldElement) -> FieldElement {
    let x = (a + b) as uint32
    return field_reduce_once(x)
}

// field_sub returns a - b mod q.
function field_sub(a: FieldElement, b: FieldElement) -> FieldElement {
    let x = (a - b + Q) as uint32
    return field_reduce_once(x)
}

// field_montgomery_mul returns a * b * R⁻¹ mod q.
function field_montgomery_mul(a: FieldElement, b: FieldElement) -> FieldElement {
    let x = (a as uint64) * (b as uint64)
    return field_montgomery_reduce(x)
}

// field_montgomery_reduce returns x * R⁻¹ mod q for x < q * R.
function field_montgomery_reduce(x: uint64) -> FieldElement {
    let t = (x as uint32) * Q_NEG_INV
    let u = (x + (t as uint64) * Q) >> 32
    return field_reduce_once(u as uint32)
}

// field_montgomery_mul_sub returns a * (b - c). This operation is fused to save a
// fieldReduceOnce after the subtraction.
function field_montgomery_mul_sub(a: FieldElement, b: FieldElement, c: FieldElement) -> FieldElement {
    let x = (a as uint64) * ((b - c + Q) as uint64)
    return field_montgomery_reduce(x)
}

// field_montgomery_add_mul returns a * b + c * d. This operation is fused to save
// a fieldReduceOnce and a fieldReduce.
function field_montgomery_add_mul(a: FieldElement, b: FieldElement, c: FieldElement, d: FieldElement) -> FieldElement {
    let mutable x = (a as uint64) * (b as uint64)
    x += (c as uint64) * (d as uint64)
    return field_montgomery_reduce(x)
}

const N = 256

// RingElement is a polynomial, an element of R_q.
type RingElement = [FieldElement; N]

// poly_add adds two ringElements or nttElements.
function poly_add<T: [FieldElement; N]>(a: T, b: T) -> T {
    let mutable s: T = T::zero()
    for i in 0..<s.length() {
        s[i] = field_add(a[i], b[i])
    }
    return s
}

// poly_sub subtracts two ringElements or nttElements.
function poly_sub<T: [FieldElement; N]>(a: T, b: T) -> T {
    let mutable s: T = T::zero()
    for i in 0..<s.length() {
        s[i] = field_sub(a[i], b[i])
    }
    return s
}

// NttElement is an NTT representation, an element of T_q.
type NttElement = [FieldElement; N]

// zetas are the values ζ^BitRev₈(k) mod q for each index k, converted to the
// Montgomery domain.
let zetas = ([FieldElement; 256]) { 4193792, 25847, 5771523, 7861508, 237124, 7602457, 7504169, 466468, 1826347, 2353451, 8021166, 6288512, 3119733, 5495562, 3111497, 2680103, 2725464, 1024112, 7300517, 3585928, 7830929, 7260833, 2619752, 6271868, 6262231, 4520680, 6980856, 5102745, 1757237, 8360995, 4010497, 280005, 2706023, 95776, 3077325, 3530437, 6718724, 4788269, 5842901, 3915439, 4519302, 5336701, 3574422, 5512770, 3539968, 8079950, 2348700, 7841118, 6681150, 6736599, 3505694, 4558682, 3507263, 6239768, 6779997, 3699596, 811944, 531354, 954230, 3881043, 3900724, 5823537, 2071892, 5582638, 4450022, 6851714, 4702672, 5339162, 6927966, 3475950, 2176455, 6795196, 7122806, 1939314, 4296819, 7380215, 5190273, 5223087, 4747489, 126922, 3412210, 7396998, 2147896, 2715295, 5412772, 4686924, 7969390, 5903370, 7709315, 7151892, 8357436, 7072248, 7998430, 1349076, 1852771, 6949987, 5037034, 264944, 508951, 3097992, 44288, 7280319, 904516, 3958618, 4656075, 8371839, 1653064, 5130689, 2389356, 8169440, 759969, 7063561, 189548, 4827145, 3159746, 6529015, 5971092, 8202977, 1315589, 1341330, 1285669, 6795489, 7567685, 6940675, 5361315, 4499357, 4751448, 3839961, 2091667, 3407706, 2316500, 3817976, 5037939, 2244091, 5933984, 4817955, 266997, 2434439, 7144689, 3513181, 4860065, 4621053, 7183191, 5187039, 900702, 1859098, 909542, 819034, 495491, 6767243, 8337157, 7857917, 7725090, 5257975, 2031748, 3207046, 4823422, 7855319, 7611795, 4784579, 342297, 286988, 5942594, 4108315, 3437287, 5038140, 1735879, 203044, 2842341, 2691481, 5790267, 1265009, 4055324, 1247620, 2486353, 1595974, 4613401, 1250494, 2635921, 4832145, 5386378, 1869119, 1903435, 7329447, 7047359, 1237275, 5062207, 6950192, 7929317, 1312455, 3306115, 6417775, 7100756, 1917081, 5834105, 7005614, 1500165, 777191, 2235880, 3406031, 7838005, 5548557, 6709241, 6533464, 5796124, 4656147, 594136, 4603424, 6366809, 2432395, 2454455, 8215696, 1957272, 3369112, 185531, 7173032, 5196991, 162844, 1616392, 3014001, 810149, 1652634, 4686184, 6581310, 5341501, 3523897, 3866901, 269760, 2213111, 7404533, 1717735, 472078, 7953734, 1723600, 6577327, 1910376, 6712985, 7276084, 8119771, 4546524, 5441381, 6144432, 7959518, 6094090, 183443, 7403526, 1612842, 4834730, 7826001, 3919660, 8332111, 7018208, 3937738, 1400424, 7534263, 1976782 }

// ntt maps a ringElement to its nttElement representation.
// It implements NTT, according to FIPS 203, Algorithm 9.
function ntt(mutable f: RingElement) -> NttElement {
    let mutable m: uint8 = 0
    {
        let mutable len = 128
        while len >= 8 {
            {
                let mutable start = 0
                while start < 256 {
                    m += 1
                    let zeta = zetas[m]
                    let _mdef_0_0 = f[start..<start + len]
                    let _mdef_0_1 = f[start + len..<start + len + len]
                    let mutable f = _mdef_0_0
                    let mutable flen = _mdef_0_1
                    {
                        let mutable j = 0
                        while j < len {
                            let mutable t = field_montgomery_mul(zeta, flen[j])
                            flen[j] = field_sub(f[j], t)
                            f[j] = field_add(f[j], t)
                            t = field_montgomery_mul(zeta, flen[j + 1])
                            flen[j + 1] = field_sub(f[j + 1], t)
                            f[j + 1] = field_add(f[j + 1], t)
                            j += 2
                        }
                    }
                    start += 2 * len
                }
            }
            len /= 2
        }
    }
    {
        let mutable start = 0
        while start < 256 {
            m += 1
            let zeta = zetas[m]
            let mutable t = field_montgomery_mul(zeta, f[start + 4])
            f[start + 4] = field_sub(f[start], t)
            f[start] = field_add(f[start], t)
            t = field_montgomery_mul(zeta, f[start + 5])
            f[start + 5] = field_sub(f[start + 1], t)
            f[start + 1] = field_add(f[start + 1], t)
            t = field_montgomery_mul(zeta, f[start + 6])
            f[start + 6] = field_sub(f[start + 2], t)
            f[start + 2] = field_add(f[start + 2], t)
            t = field_montgomery_mul(zeta, f[start + 7])
            f[start + 7] = field_sub(f[start + 3], t)
            f[start + 3] = field_add(f[start + 3], t)
            start += 8
        }
    }
    {
        let mutable start = 0
        while start < 256 {
            m += 1
            let zeta = zetas[m]
            let mutable t = field_montgomery_mul(zeta, f[start + 2])
            f[start + 2] = field_sub(f[start], t)
            f[start] = field_add(f[start], t)
            t = field_montgomery_mul(zeta, f[start + 3])
            f[start + 3] = field_sub(f[start + 1], t)
            f[start + 1] = field_add(f[start + 1], t)
            start += 4
        }
    }
    {
        let mutable start = 0
        while start < 256 {
            m += 1
            let zeta = zetas[m]
            let t = field_montgomery_mul(zeta, f[start + 1])
            f[start + 1] = field_sub(f[start], t)
            f[start] = field_add(f[start], t)
            start += 2
        }
    }
    return f as NttElement
}

// inverse_ntt maps a nttElement back to the ringElement it represents.
// It implements NTT⁻¹, according to FIPS 203, Algorithm 10.
function inverse_ntt(mutable f: NttElement) -> RingElement {
    let mutable m: uint8 = 255
    {
        let mutable start = 0
        while start < 256 {
            let zeta = zetas[m]
            m -= 1
            let t = f[start]
            f[start] = field_add(t, f[start + 1])
            f[start + 1] = field_montgomery_mul_sub(zeta, f[start + 1], t)
            start += 2
        }
    }
    {
        let mutable start = 0
        while start < 256 {
            let zeta = zetas[m]
            m -= 1
            let mutable t = f[start]
            f[start] = field_add(t, f[start + 2])
            f[start + 2] = field_montgomery_mul_sub(zeta, f[start + 2], t)
            t = f[start + 1]
            f[start + 1] = field_add(t, f[start + 3])
            f[start + 3] = field_montgomery_mul_sub(zeta, f[start + 3], t)
            start += 4
        }
    }
    {
        let mutable start = 0
        while start < 256 {
            let zeta = zetas[m]
            m -= 1
            let mutable t = f[start]
            f[start] = field_add(t, f[start + 4])
            f[start + 4] = field_montgomery_mul_sub(zeta, f[start + 4], t)
            t = f[start + 1]
            f[start + 1] = field_add(t, f[start + 5])
            f[start + 5] = field_montgomery_mul_sub(zeta, f[start + 5], t)
            t = f[start + 2]
            f[start + 2] = field_add(t, f[start + 6])
            f[start + 6] = field_montgomery_mul_sub(zeta, f[start + 6], t)
            t = f[start + 3]
            f[start + 3] = field_add(t, f[start + 7])
            f[start + 7] = field_montgomery_mul_sub(zeta, f[start + 7], t)
            start += 8
        }
    }
    {
        let mutable len = 8
        while len < 256 {
            {
                let mutable start = 0
                while start < 256 {
                    let zeta = zetas[m]
                    m -= 1
                    let _mdef_1_0 = f[start..<start + len]
                    let _mdef_1_1 = f[start + len..<start + len + len]
                    let mutable f = _mdef_1_0
                    let mutable flen = _mdef_1_1
                    {
                        let mutable j = 0
                        while j < len {
                            let mutable t = f[j]
                            f[j] = field_add(t, flen[j])
                            flen[j] = field_montgomery_mul_sub(zeta, flen[j], t)
                            t = f[j + 1]
                            f[j + 1] = field_add(t, flen[j + 1])
                            flen[j + 1] = field_montgomery_mul_sub(zeta, flen[j + 1], t)
                            j += 2
                        }
                    }
                    start += 2 * len
                }
            }
            len *= 2
        }
    }
    for i in 0..<f.length() {
        f[i] = field_montgomery_mul(f[i], 16382)
    }
    return f as RingElement
}

// ntt_mul multiplies two nttElements.
function ntt_mul(a: NttElement, b: NttElement) -> NttElement {
    let mutable p: NttElement = NttElement::zero()
    for i in 0..<p.length() {
        p[i] = field_montgomery_mul(a[i], b[i])
    }
    return p
}

// sample_ntt samples an nttElement uniformly at random from the seed rho and the
// indices s and r. It implements Step 3 of ExpandA, RejNTTPoly, and
// CoeffFromThreeBytes from FIPS 204, passing in ρ, s, and r instead of ρ'.
function sample_ntt(rho: [byte], s: byte, r: byte) -> NttElement {
    let mutable g = sha3::new_shake128()
    g.write(rho)
    g.write([s, r])
    let mutable a: NttElement = NttElement::zero()
    let mutable j: integer = 0
    let buf: [byte; 168] = ([byte; 168])::zero()
    let mutable off = buf.length()
    while j < N {
        if off >= buf.length() {
            g.read(buf[..])
            off = 0
        }
        let v = (buf[off] as uint32) | ((buf[off + 1] as uint32) << 8) | ((buf[off + 2] as uint32) << 16)
        off += 3
        let (f, err) = field_to_montgomery(v & 0b01111111_11111111_11111111)
        if err != nil {
            continue
        }
        a[j] = f
        j += 1
    }
    return a
}

// sample_bounded_poly samples a ringElement with coefficients in [−η, η] from the
// seed rho and the index r. It implements RejBoundedPoly and CoeffFromHalfByte
// from FIPS 204, passing in ρ and r separately from ExpandS.
function sample_bounded_poly(rho: [byte], r: byte, p: Parameters) -> RingElement {
    let mutable h = sha3::new_shake256()
    h.write(rho)
    h.write([r, 0])
    let mutable a: RingElement = RingElement::zero()
    let mutable j: integer = 0
    let buf: [byte; 136] = ([byte; 136])::zero()
    let mutable off = buf.length()
    loop {
        if off >= buf.length() {
            h.read(buf[..])
            off = 0
        }
        let z0 = buf[off] & 0x0F
        let z1 = buf[off] >> 4
        off += 1
        let (mutable coeff, mutable ok) = coeff_from_half_byte(z0, p)
        if ok {
            a[j] = coeff
            j += 1
        }
        if j >= a.length() {
            break
        }
        (coeff, ok) = coeff_from_half_byte(z1, p)
        if ok {
            a[j] = coeff
            j += 1
        }
        if j >= a.length() {
            break
        }
    }
    return a
}

// sample_in_ball samples a ringElement with coefficients in {−1, 0, 1}, and τ
// non-zero coefficients. It is not constant-time.
function sample_in_ball(rho: [byte], p: Parameters) -> RingElement {
    let mutable h = sha3::new_shake256()
    h.write(rho)
    let s = ([byte])::with_length(8)
    h.read(s)
    let mutable c: RingElement = RingElement::zero()
    {
        let mutable i = 256 - p.τ
        while i < 256 {
            let j = ([byte])::with_length(1)
            h.read(j)
            while j[0] > i as byte {
                h.read(j)
            }
            c[i] = c[j[0]]
            let bit_idx = i + p.τ - 256
            let bit = (s[bit_idx / 8] >> (bit_idx % 8)) & 1
            if bit == 0 {
                c[j[0]] = ONE
            } else {
                c[j[0]] = MINUS_ONE
            }
            i += 1
        }
    }
    return c
}

// coeff_from_half_byte implements CoeffFromHalfByte from FIPS 204.
// It maps a value in [0, 15] to a coefficient in [−η, η]
function coeff_from_half_byte(b: byte, p: Parameters) -> (FieldElement, boolean) {
    if b > 15 {
        panic("internal error: half-byte out of range")
    }
    when p.η is {
        2 => {
            if b > 14 {
                return (0, false)
            }
            // Calculate b % 5 with Barrett reduction, to avoid a potentially
            // variable-time division.
            const BARRETT_MULTIPLIER = 0x3334
            const BARRETT_SHIFT = 16
            let quotient = ((b as uint32) * BARRETT_MULTIPLIER) >> BARRETT_SHIFT
            let remainder = (b as uint32) - quotient * 5
            return (field_sub_to_montgomery(2, remainder), true)
        }
        4 => {
            if b > 8 {
                return (0, false)
            }
            return (field_sub_to_montgomery(4, b as uint32), true)
        }
        _ => {
            panic("internal error: unsupported η")
        }
    }
}

// power2_round implements Power2Round from FIPS 204.
// It separates the bottom d = 13 bits of each 23-bit coefficient, rounding the
// high part based on the low part, and correcting the low part accordingly.
function power2_round(r: FieldElement) -> (uint16, FieldElement) {
    let rr = field_from_montgomery(r)
    let mutable r1 = rr + (1 << 12) - 1
    r1 >>= 13
    let r0 = field_sub_to_montgomery(rr, r1 << 13)
    return (r1 as uint16, r0)
}

// high_bits implements HighBits from FIPS 204.
function high_bits(r: RingElement, p: Parameters) -> [byte; N] {
    let mutable w: [byte; N] = ([byte; 256])::zero()
    when p.γ2 is {
        32 => {
            for i in 0..<N {
                w[i] = high_bits32(field_from_montgomery(r[i]))
            }
        }
        88 => {
            for i in 0..<N {
                w[i] = high_bits88(field_from_montgomery(r[i]))
            }
        }
        _ => {
            panic("mldsa: internal error: unsupported γ2")
        }
    }
    return w
}

// use_hint implements UseHint from FIPS 204.
// It is not constant-time.
function use_hint(r: RingElement, h: [byte; N], p: Parameters) -> [byte; N] {
    let mutable w: [byte; N] = ([byte; 256])::zero()
    when p.γ2 is {
        32 => {
            for i in 0..<N {
                w[i] = use_hint32(r[i], h[i])
            }
        }
        88 => {
            for i in 0..<N {
                w[i] = use_hint88(r[i], h[i])
            }
        }
        _ => {
            panic("mldsa: internal error: unsupported γ2")
        }
    }
    return w
}

// make_hint implements MakeHint from FIPS 204.
function make_hint(ct0: RingElement, w: RingElement, cs2: RingElement, p: Parameters) -> ([byte; N], integer) {
    let mutable h: [byte; N] = ([byte; 256])::zero()
    let mutable count1s: integer = 0
    when p.γ2 is {
        32 => {
            for i in 0..<N {
                h[i] = make_hint32(ct0[i], w[i], cs2[i])
                count1s += h[i] as integer
            }
        }
        88 => {
            for i in 0..<N {
                h[i] = make_hint88(ct0[i], w[i], cs2[i])
                count1s += h[i] as integer
            }
        }
        _ => {
            panic("mldsa: internal error: unsupported γ2")
        }
    }
    return (h, count1s)
}

// high_bits32 implements HighBits from FIPS 204 for γ2 = (q - 1) / 32.
function high_bits32(x: uint32) -> byte {
    let mutable r1 = (x + 127) >> 7
    r1 = (r1 * 1025 + (1 << 21)) >> 22
    r1 &= 0b1111
    return r1 as byte
}

// decompose32 implements Decompose from FIPS 204 for γ2 = (q - 1) / 32.
// r1 is in [0, 15].
function decompose32(r: FieldElement) -> (byte, int32) {
    let mutable r1: byte = 0
    let mutable r0: int32 = 0
    let x = field_from_montgomery(r)
    r1 = high_bits32(x)
    r0 = (x as int32) - (r1 as int32) * 2 * (Q - 1) / 32
    r0 = constant_time_select_less_or_equal(Q / 2 + 1, r0, r0 - Q, r0)
    return (r1, r0)
}

// use_hint32 implements UseHint from FIPS 204 for γ2 = (q - 1) / 32.
function use_hint32(r: FieldElement, hint: byte) -> byte {
    const M = 16
    let (mutable r1, r0) = decompose32(r)
    if hint == 1 {
        if r0 > 0 {
            r1 = (r1 + 1) % M
        } else {
            r1 = (r1 - 1) % M
        }
    }
    return r1
}

// make_hint32 implements MakeHint from FIPS 204 for γ2 = (q - 1) / 32.
function make_hint32(ct0: FieldElement, w: FieldElement, cs2: FieldElement) -> byte {
    let r_plus_z = field_sub(w, cs2)
    let v1 = high_bits32(field_from_montgomery(r_plus_z))
    let r1 = high_bits32(field_from_montgomery(field_add(r_plus_z, ct0)))
    return (constanttime::byte_eq(v1, r1) ^ 1) as byte
}

// high_bits88 implements HighBits from FIPS 204 for γ2 = (q - 1) / 88.
function high_bits88(x: uint32) -> byte {
    let mutable r1 = (x + 127) >> 7
    r1 = (r1 * 11275 + (1 << 23)) >> 24
    r1 = constant_time_select_equal(r1, 44, 0, r1)
    return r1 as byte
}

// decompose88 implements Decompose from FIPS 204 for γ2 = (q - 1) / 88.
// r1 is in [0, 43].
function decompose88(r: FieldElement) -> (byte, int32) {
    let mutable r1: byte = 0
    let mutable r0: int32 = 0
    let x = field_from_montgomery(r)
    r1 = high_bits88(x)
    r0 = (x as int32) - (r1 as int32) * 2 * (Q - 1) / 88
    r0 = constant_time_select_less_or_equal(Q / 2 + 1, r0, r0 - Q, r0)
    return (r1, r0)
}

// use_hint88 implements UseHint from FIPS 204 for γ2 = (q - 1) / 88.
function use_hint88(r: FieldElement, hint: byte) -> byte {
    const M = 44
    let (mutable r1, r0) = decompose88(r)
    if hint == 1 {
        if r0 > 0 {
            if r1 == M - 1 {
                r1 = 0
            } else {
                r1 += 1
            }
        } else {
            if r1 == 0 {
                r1 = M - 1
            } else {
                r1 -= 1
            }
        }
    }
    return r1
}

// make_hint88 implements MakeHint from FIPS 204 for γ2 = (q - 1) / 88.
function make_hint88(ct0: FieldElement, w: FieldElement, cs2: FieldElement) -> byte {
    let r_plus_z = field_sub(w, cs2)
    let v1 = high_bits88(field_from_montgomery(r_plus_z))
    let r1 = high_bits88(field_from_montgomery(field_add(r_plus_z, ct0)))
    return (constanttime::byte_eq(v1, r1) ^ 1) as byte
}

// bit_pack implements BitPack(r mod± q, γ₁-1, γ₁), which packs the centered
// coefficients of r into little-endian γ1+1-bit chunks. It appends to buf.
// It must only be applied to r with coefficients in [−γ₁+1, γ₁], as
// guaranteed by the rejection conditions in Sign.
function bit_pack(b: [byte], r: RingElement, p: Parameters) -> [byte] {
    when p.γ1 is {
        17 => {
            return bit_pack18(b, r)
        }
        19 => {
            return bit_pack20(b, r)
        }
        _ => {
            panic("mldsa: internal error: unsupported γ1")
        }
    }
}

// bit_pack18 implements BitPack(r mod± q, 2¹⁷-1, 2¹⁷), which packs the centered
// coefficients of r into little-endian 18-bit chunks. It appends to buf.
// It must only be applied to r with coefficients in [−2¹⁷+1, 2¹⁷], as
// guaranteed by the rejection conditions in Sign.
function bit_pack18(buf: [byte], r: RingElement) -> [byte] {
    let (out, mutable v) = slice_for_append(buf, 18 * N / 8)
    const B = 1 << 17
    {
        let mutable i = 0
        while i < N {
            let w0 = B - field_centered_mod(r[i])
            v[0] = (w0 << 0) as byte
            v[1] = (w0 >> 8) as byte
            v[2] = (w0 >> 16) as byte
            let w1 = B - field_centered_mod(r[i + 1])
            v[2] |= (w1 << 2) as byte
            v[3] = (w1 >> 6) as byte
            v[4] = (w1 >> 14) as byte
            let w2 = B - field_centered_mod(r[i + 2])
            v[4] |= (w2 << 4) as byte
            v[5] = (w2 >> 4) as byte
            v[6] = (w2 >> 12) as byte
            let w3 = B - field_centered_mod(r[i + 3])
            v[6] |= (w3 << 6) as byte
            v[7] = (w3 >> 2) as byte
            v[8] = (w3 >> 10) as byte
            v = v[4 * 18 / 8..]
            i += 4
        }
    }
    return out
}

// bit_pack20 implements BitPack(r mod± q, 2¹⁹-1, 2¹⁹), which packs the centered
// coefficients of r into little-endian 20-bit chunks. It appends to buf.
// It must only be applied to r with coefficients in [−2¹⁹+1, 2¹⁹], as
// guaranteed by the rejection conditions in Sign.
function bit_pack20(buf: [byte], r: RingElement) -> [byte] {
    let (out, mutable v) = slice_for_append(buf, 20 * N / 8)
    const B = 1 << 19
    {
        let mutable i = 0
        while i < N {
            let w0 = B - field_centered_mod(r[i])
            v[0] = (w0 << 0) as byte
            v[1] = (w0 >> 8) as byte
            v[2] = (w0 >> 16) as byte
            let w1 = B - field_centered_mod(r[i + 1])
            v[2] |= (w1 << 4) as byte
            v[3] = (w1 >> 4) as byte
            v[4] = (w1 >> 12) as byte
            v = v[2 * 20 / 8..]
            i += 2
        }
    }
    return out
}

// bit_unpack implements BitUnpack(v, 2^γ1-1, 2^γ1), which unpacks each γ1+1 bits
// in little-endian into a coefficient in [-2^γ1+1, 2^γ1].
function bit_unpack(v: [byte], p: Parameters) -> RingElement {
    when p.γ1 is {
        17 => {
            return bit_unpack18(v)
        }
        19 => {
            return bit_unpack20(v)
        }
        _ => {
            panic("mldsa: internal error: unsupported γ1")
        }
    }
}

// bit_unpack18 implements BitUnpack(v, 2¹⁷-1, 2¹⁷), which unpacks each 18 bits
// in little-endian into a coefficient in [-2¹⁷+1, 2¹⁷].
function bit_unpack18(mutable v: [byte]) -> RingElement {
    if v.length() != 18 * N / 8 {
        panic("mldsa: internal error: invalid bitUnpack18 input length")
    }
    const B = 1 << 17
    const MASK18 = (1 << 18) - 1
    let mutable r: RingElement = RingElement::zero()
    {
        let mutable i = 0
        while i < N {
            let w0 = (v[0] as uint32) | ((v[1] as uint32) << 8) | ((v[2] as uint32) << 16)
            r[i + 0] = field_sub_to_montgomery(B, w0 & MASK18)
            let w1 = ((v[2] as uint32) >> 2) | ((v[3] as uint32) << 6) | ((v[4] as uint32) << 14)
            r[i + 1] = field_sub_to_montgomery(B, w1 & MASK18)
            let w2 = ((v[4] as uint32) >> 4) | ((v[5] as uint32) << 4) | ((v[6] as uint32) << 12)
            r[i + 2] = field_sub_to_montgomery(B, w2 & MASK18)
            let w3 = ((v[6] as uint32) >> 6) | ((v[7] as uint32) << 2) | ((v[8] as uint32) << 10)
            r[i + 3] = field_sub_to_montgomery(B, w3 & MASK18)
            v = v[4 * 18 / 8..]
            i += 4
        }
    }
    return r
}

// bit_unpack20 implements BitUnpack(v, 2¹⁹-1, 2¹⁹), which unpacks each 20 bits
// in little-endian into a coefficient in [-2¹⁹+1, 2¹⁹].
function bit_unpack20(mutable v: [byte]) -> RingElement {
    if v.length() != 20 * N / 8 {
        panic("mldsa: internal error: invalid bitUnpack20 input length")
    }
    const B = 1 << 19
    const MASK20 = (1 << 20) - 1
    let mutable r: RingElement = RingElement::zero()
    {
        let mutable i = 0
        while i < N {
            let w0 = (v[0] as uint32) | ((v[1] as uint32) << 8) | ((v[2] as uint32) << 16)
            r[i + 0] = field_sub_to_montgomery(B, w0 & MASK20)
            let w1 = ((v[2] as uint32) >> 4) | ((v[3] as uint32) << 4) | ((v[4] as uint32) << 12)
            r[i + 1] = field_sub_to_montgomery(B, w1 & MASK20)
            v = v[2 * 20 / 8..]
            i += 2
        }
    }
    return r
}

// slice_for_append takes a slice and a requested number of bytes. It returns a
// slice with the contents of the given slice followed by that many bytes and a
// second slice that aliases into it and contains only the extra bytes. If the
// original slice has sufficient capacity then no allocation is performed.
function slice_for_append(in: [byte], n: integer) -> ([byte], [byte]) {
    let mutable head: [byte] = nil
    let mutable tail: [byte] = nil
    {
        let total = in.length() + n
        if in.capacity() >= total {
            head = in[..<total]
        } else {
            head = ([byte])::with_length(total)
            head.copy_from(in)
        }
    }
    tail = head[in.length()..]
    return (head, tail)
}

// constant_time_select_less_or_equal returns yes if a <= b, no otherwise, in constant time.
function constant_time_select_less_or_equal(a: int32, b: int32, yes: int32, no: int32) -> int32 {
    return constanttime::select(constanttime::less_or_eq(a as integer, b as integer), yes as integer, no as integer) as int32
}

// constant_time_select_equal returns yes if a == b, no otherwise, in constant time.
function constant_time_select_equal(a: uint32, b: uint32, yes: uint32, no: uint32) -> uint32 {
    return constanttime::select(constanttime::eq(a as int32, b as int32), yes as integer, no as integer) as uint32
}

// constant_time_abs returns the absolute value of x in constant time.
function constant_time_abs(x: int32) -> uint32 {
    return constant_time_select_less_or_equal(0, x, x, -x) as uint32
}
