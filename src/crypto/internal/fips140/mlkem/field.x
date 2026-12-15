// Copyright 2024 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.3 — src/crypto/internal/fips140/mlkem/field.x
module mlkem

import crypto.internal.fips140.sha3
import crypto.internal.fips140deps.byteorder
import errors

// FieldElement is an integer modulo q, an element of ℤ_q. It is always reduced.
type FieldElement = uint16

// field_check_reduced checks that a value a is < q.
function field_check_reduced(a: uint16) -> (FieldElement, Error) {
    if a >= Q {
        return (0, errors::new("unreduced field element"))
    }
    return (a as FieldElement, nil)
}

// field_reduce_once reduces a value a < 2q.
function field_reduce_once(a: uint16) -> FieldElement {
    let mutable x = a - Q
    x += (x >> 15) * Q
    return x as FieldElement
}

function field_add(a: FieldElement, b: FieldElement) -> FieldElement {
    let x = (a + b) as uint16
    return field_reduce_once(x)
}

function field_sub(a: FieldElement, b: FieldElement) -> FieldElement {
    let x = (a - b + Q) as uint16
    return field_reduce_once(x)
}

const BARRETT_MULTIPLIER = 5039

const BARRETT_SHIFT = 24

// field_reduce reduces a value a < 2q² using Barrett reduction, to avoid
// potentially variable-time division.
function field_reduce(a: uint32) -> FieldElement {
    let quotient = (((a as uint64) * BARRETT_MULTIPLIER) >> BARRETT_SHIFT) as uint32
    return field_reduce_once((a - quotient * Q) as uint16)
}

function field_mul(a: FieldElement, b: FieldElement) -> FieldElement {
    let x = (a as uint32) * (b as uint32)
    return field_reduce(x)
}

// field_mul_sub returns a * (b - c). This operation is fused to save a
// fieldReduceOnce after the subtraction.
function field_mul_sub(a: FieldElement, b: FieldElement, c: FieldElement) -> FieldElement {
    let x = (a as uint32) * ((b - c + Q) as uint32)
    return field_reduce(x)
}

// field_add_mul returns a * b + c * d. This operation is fused to save a
// fieldReduceOnce and a fieldReduce.
function field_add_mul(a: FieldElement, b: FieldElement, c: FieldElement, d: FieldElement) -> FieldElement {
    let mutable x = (a as uint32) * (b as uint32)
    x += (c as uint32) * (d as uint32)
    return field_reduce(x)
}

// compress maps a field element uniformly to the range 0 to 2ᵈ-1, according to
// FIPS 203, Definition 4.7.
function compress(x: FieldElement, d: uint8) -> uint16 {
    let dividend = (x as uint32) << d
    let mutable quotient = (((dividend as uint64) * BARRETT_MULTIPLIER) >> BARRETT_SHIFT) as uint32
    let remainder = dividend - quotient * Q
    quotient += ((Q / 2 - remainder) >> 31) & 1
    quotient += ((Q + Q / 2 - remainder) >> 31) & 1
    let mask: uint32 = (1 << d) - 1
    return (quotient & mask) as uint16
}

// decompress maps a number x between 0 and 2ᵈ-1 uniformly to the full range of
// field elements, according to FIPS 203, Definition 4.8.
function decompress(y: uint16, d: uint8) -> FieldElement {
    let dividend = (y as uint32) * Q
    let mutable quotient = dividend >> d
    quotient += (dividend >> (d - 1)) & 1
    return quotient as FieldElement
}

// RingElement is a polynomial, an element of R_q, represented as an array
// according to FIPS 203, Section 2.4.4.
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

// poly_byte_encode appends the 384-byte encoding of f to b.
// It implements ByteEncode₁₂, according to FIPS 203, Algorithm 5.
function poly_byte_encode<T: [FieldElement; N]>(b: [byte], f: T) -> [byte] {
    let (out, mutable b_1) = slice_for_append(b, ENCODING_SIZE12)
    {
        let mutable i = 0
        while i < N {
            let x = (f[i] as uint32) | ((f[i + 1] as uint32) << 12)
            b_1[0] = x as uint8
            b_1[1] = (x >> 8) as uint8
            b_1[2] = (x >> 16) as uint8
            b_1 = b_1[3..]
            i += 2
        }
    }
    return out
}

// poly_byte_decode decodes the 384-byte encoding of a polynomial, checking that
// all the coefficients are properly reduced. This fulfills the "Modulus check"
// step of ML-KEM Encapsulation.
// It implements ByteDecode₁₂, according to FIPS 203, Algorithm 6.
function poly_byte_decode<T: [FieldElement; N]>(mutable b: [byte]) -> (T, Error) {
    if b.length() != ENCODING_SIZE12 {
        return (T {}, errors::new("mlkem: invalid encoding length"))
    }
    let mutable f: T = T::zero()
    {
        let mutable i = 0
        while i < N {
            let d = (b[0] as uint32) | ((b[1] as uint32) << 8) | ((b[2] as uint32) << 16)
            const MASK12 = 0b1111_1111_1111
            let mutable err: Error = nil
            {
                (f[i], err) = field_check_reduced((d & MASK12) as uint16)
                if err != nil {
                    return (T {}, errors::new("mlkem: invalid polynomial encoding"))
                }
            }
            {
                (f[i + 1], err) = field_check_reduced((d >> 12) as uint16)
                if err != nil {
                    return (T {}, errors::new("mlkem: invalid polynomial encoding"))
                }
            }
            b = b[3..]
            i += 2
        }
    }
    return (f, nil)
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

// ring_compress_and_encode1 appends a 32-byte encoding of a ring element to s,
// compressing one coefficients per bit.
// It implements Compress₁, according to FIPS 203, Definition 4.7,
// followed by ByteEncode₁, according to FIPS 203, Algorithm 5.
function ring_compress_and_encode1(mutable s: [byte], f: RingElement) -> [byte] {
    let (_re_0_0, mutable b) = slice_for_append(s, ENCODING_SIZE1)
    s = _re_0_0
    b.clear()
    for i in 0..<f.length() {
        b[i / 8] |= (compress(f[i], 1) << (i % 8)) as uint8
    }
    return s
}

// ring_decode_and_decompress1 decodes a 32-byte slice to a ring element where each
// bit is mapped to 0 or ⌈q/2⌋.
// It implements ByteDecode₁, according to FIPS 203, Algorithm 6,
// followed by Decompress₁, according to FIPS 203, Definition 4.8.
function ring_decode_and_decompress1(b: &[byte; ENCODING_SIZE1]) -> RingElement {
    let mutable f: RingElement = RingElement::zero()
    for i in 0..<f.length() {
        let b_i = (b[i / 8] >> (i % 8)) & 1
        const HALF_Q = (Q + 1) / 2
        f[i] = (b_i as FieldElement) * HALF_Q
    }
    return f
}

// ring_compress_and_encode4 appends a 128-byte encoding of a ring element to s,
// compressing two coefficients per byte.
// It implements Compress₄, according to FIPS 203, Definition 4.7,
// followed by ByteEncode₄, according to FIPS 203, Algorithm 5.
function ring_compress_and_encode4(mutable s: [byte], f: RingElement) -> [byte] {
    let (_re_1_0, mutable b) = slice_for_append(s, ENCODING_SIZE4)
    s = _re_1_0
    {
        let mutable i = 0
        while i < N {
            b[i / 2] = (compress(f[i], 4) | (compress(f[i + 1], 4) << 4)) as uint8
            i += 2
        }
    }
    return s
}

// ring_decode_and_decompress4 decodes a 128-byte encoding of a ring element where
// each four bits are mapped to an equidistant distribution.
// It implements ByteDecode₄, according to FIPS 203, Algorithm 6,
// followed by Decompress₄, according to FIPS 203, Definition 4.8.
function ring_decode_and_decompress4(b: &[byte; ENCODING_SIZE4]) -> RingElement {
    let mutable f: RingElement = RingElement::zero()
    {
        let mutable i = 0
        while i < N {
            f[i] = decompress((b[i / 2] & 0b1111) as uint16, 4) as FieldElement
            f[i + 1] = decompress((b[i / 2] >> 4) as uint16, 4) as FieldElement
            i += 2
        }
    }
    return f
}

// ring_compress_and_encode10 appends a 320-byte encoding of a ring element to s,
// compressing four coefficients per five bytes.
// It implements Compress₁₀, according to FIPS 203, Definition 4.7,
// followed by ByteEncode₁₀, according to FIPS 203, Algorithm 5.
function ring_compress_and_encode10(mutable s: [byte], f: RingElement) -> [byte] {
    let (_re_2_0, mutable b) = slice_for_append(s, ENCODING_SIZE10)
    s = _re_2_0
    {
        let mutable i = 0
        while i < N {
            let mutable x: uint64 = 0
            x |= compress(f[i], 10) as uint64
            x |= (compress(f[i + 1], 10) as uint64) << 10
            x |= (compress(f[i + 2], 10) as uint64) << 20
            x |= (compress(f[i + 3], 10) as uint64) << 30
            b[0] = x as uint8
            b[1] = (x >> 8) as uint8
            b[2] = (x >> 16) as uint8
            b[3] = (x >> 24) as uint8
            b[4] = (x >> 32) as uint8
            b = b[5..]
            i += 4
        }
    }
    return s
}

// ring_decode_and_decompress10 decodes a 320-byte encoding of a ring element where
// each ten bits are mapped to an equidistant distribution.
// It implements ByteDecode₁₀, according to FIPS 203, Algorithm 6,
// followed by Decompress₁₀, according to FIPS 203, Definition 4.8.
function ring_decode_and_decompress10(bb: &[byte; ENCODING_SIZE10]) -> RingElement {
    let mutable b = bb[..]
    let mutable f: RingElement = RingElement::zero()
    {
        let mutable i = 0
        while i < N {
            let x = (b[0] as uint64) | ((b[1] as uint64) << 8) | ((b[2] as uint64) << 16) | ((b[3] as uint64) << 24) | ((b[4] as uint64) << 32)
            b = b[5..]
            f[i] = decompress(((x >> 0) & 0b11_1111_1111) as uint16, 10) as FieldElement
            f[i + 1] = decompress(((x >> 10) & 0b11_1111_1111) as uint16, 10) as FieldElement
            f[i + 2] = decompress(((x >> 20) & 0b11_1111_1111) as uint16, 10) as FieldElement
            f[i + 3] = decompress(((x >> 30) & 0b11_1111_1111) as uint16, 10) as FieldElement
            i += 4
        }
    }
    return f
}

// ring_compress_and_encode appends an encoding of a ring element to s,
// compressing each coefficient to d bits.
// It implements Compress, according to FIPS 203, Definition 4.7,
// followed by ByteEncode, according to FIPS 203, Algorithm 5.
function ring_compress_and_encode(mutable s: [byte], f: RingElement, d: uint8) -> [byte] {
    let mutable b: byte = 0
    let mutable b_idx: uint8 = 0
    {
        let mutable i = 0
        while i < N {
            let c = compress(f[i], d)
            let mutable c_idx: uint8 = 0
            while c_idx < d {
                b |= ((c >> c_idx) as byte) << b_idx
                let bits = min(8 - b_idx, d - c_idx)
                b_idx += bits
                c_idx += bits
                if b_idx == 8 {
                    s = s.appending(b)
                    b = 0
                    b_idx = 0
                }
            }
            i += 1
        }
    }
    if b_idx != 0 {
        panic("mlkem: internal error: bitsFilled != 0")
    }
    return s
}

// ring_decode_and_decompress decodes an encoding of a ring element where
// each d bits are mapped to an equidistant distribution.
// It implements ByteDecode, according to FIPS 203, Algorithm 6,
// followed by Decompress, according to FIPS 203, Definition 4.8.
function ring_decode_and_decompress(mutable b: [byte], d: uint8) -> RingElement {
    let mutable f: RingElement = RingElement::zero()
    let mutable b_idx: uint8 = 0
    {
        let mutable i = 0
        while i < N {
            let mutable c: uint16 = 0
            let mutable c_idx: uint8 = 0
            while c_idx < d {
                c |= ((b[0] >> b_idx) as uint16) << c_idx
                c &= (1 << d) - 1
                let bits = min(8 - b_idx, d - c_idx)
                b_idx += bits
                c_idx += bits
                if b_idx == 8 {
                    b = b[1..]
                    b_idx = 0
                }
            }
            f[i] = decompress(c, d) as FieldElement
            i += 1
        }
    }
    if b.length() != 0 {
        panic("mlkem: internal error: leftover bytes")
    }
    return f
}

// ring_compress_and_encode5 appends a 160-byte encoding of a ring element to s,
// compressing eight coefficients per five bytes.
// It implements Compress₅, according to FIPS 203, Definition 4.7,
// followed by ByteEncode₅, according to FIPS 203, Algorithm 5.
function ring_compress_and_encode5(s: [byte], f: RingElement) -> [byte] {
    return ring_compress_and_encode(s, f, 5)
}

// ring_decode_and_decompress5 decodes a 160-byte encoding of a ring element where
// each five bits are mapped to an equidistant distribution.
// It implements ByteDecode₅, according to FIPS 203, Algorithm 6,
// followed by Decompress₅, according to FIPS 203, Definition 4.8.
function ring_decode_and_decompress5(bb: &[byte; ENCODING_SIZE5]) -> RingElement {
    return ring_decode_and_decompress(bb[..], 5)
}

// ring_compress_and_encode11 appends a 352-byte encoding of a ring element to s,
// compressing eight coefficients per eleven bytes.
// It implements Compress₁₁, according to FIPS 203, Definition 4.7,
// followed by ByteEncode₁₁, according to FIPS 203, Algorithm 5.
function ring_compress_and_encode11(s: [byte], f: RingElement) -> [byte] {
    return ring_compress_and_encode(s, f, 11)
}

// ring_decode_and_decompress11 decodes a 352-byte encoding of a ring element where
// each eleven bits are mapped to an equidistant distribution.
// It implements ByteDecode₁₁, according to FIPS 203, Algorithm 6,
// followed by Decompress₁₁, according to FIPS 203, Definition 4.8.
function ring_decode_and_decompress11(bb: &[byte; ENCODING_SIZE11]) -> RingElement {
    return ring_decode_and_decompress(bb[..], 11)
}

// sample_poly_cbd draws a ringElement from the special Dη distribution given a
// stream of random bytes generated by the PRF function, according to FIPS 203,
// Algorithm 8 and Definition 4.3.
function sample_poly_cbd(s: [byte], b: byte) -> RingElement {
    let mutable prf = sha3::new_shake256()
    prf.write(s)
    prf.write([b])
    let b_8 = ([byte])::with_length(64 * 2)
    prf.read(b_8)
    let mutable f: RingElement = RingElement::zero()
    {
        let mutable i = 0
        while i < N {
            let b = b_8[i / 2]
            let b_7 = b >> 7
            let b_6 = (b >> 6) & 1
            let b_5 = (b >> 5) & 1
            let b_4 = (b >> 4) & 1
            let b_3 = (b >> 3) & 1
            let b_2 = (b >> 2) & 1
            let b_1 = (b >> 1) & 1
            let b_0 = b & 1
            f[i] = field_sub((b_0 + b_1) as FieldElement, (b_2 + b_3) as FieldElement)
            f[i + 1] = field_sub((b_4 + b_5) as FieldElement, (b_6 + b_7) as FieldElement)
            i += 2
        }
    }
    return f
}

// NttElement is an NTT representation, an element of T_q, represented as an
// array according to FIPS 203, Section 2.4.4.
type NttElement = [FieldElement; N]

// gammas are the values ζ^2BitRev7(i)+1 mod q for each index i, according to
// FIPS 203, Appendix A (with negative values reduced to positive).
let gammas = ([FieldElement; 128]) { 17, 3312, 2761, 568, 583, 2746, 2649, 680, 1637, 1692, 723, 2606, 2288, 1041, 1100, 2229, 1409, 1920, 2662, 667, 3281, 48, 233, 3096, 756, 2573, 2156, 1173, 3015, 314, 3050, 279, 1703, 1626, 1651, 1678, 2789, 540, 1789, 1540, 1847, 1482, 952, 2377, 1461, 1868, 2687, 642, 939, 2390, 2308, 1021, 2437, 892, 2388, 941, 733, 2596, 2337, 992, 268, 3061, 641, 2688, 1584, 1745, 2298, 1031, 2037, 1292, 3220, 109, 375, 2954, 2549, 780, 2090, 1239, 1645, 1684, 1063, 2266, 319, 3010, 2773, 556, 757, 2572, 2099, 1230, 561, 2768, 2466, 863, 2594, 735, 2804, 525, 1092, 2237, 403, 2926, 1026, 2303, 1143, 2186, 2150, 1179, 2775, 554, 886, 2443, 1722, 1607, 1212, 2117, 1874, 1455, 1029, 2300, 2110, 1219, 2935, 394, 885, 2444, 2154, 1175 }

// ntt_mul multiplies two nttElements.
// It implements MultiplyNTTs, according to FIPS 203, Algorithm 11.
function ntt_mul(f: NttElement, g: NttElement) -> NttElement {
    let mutable h: NttElement = NttElement::zero()
    {
        let mutable i = 0
        while i < 256 {
            let a0 = f[i]
            let a1 = f[i + 1]
            let b0 = g[i]
            let b1 = g[i + 1]
            h[i] = field_add_mul(a0, b0, field_mul(a1, b1), gammas[i / 2])
            h[i + 1] = field_add_mul(a0, b1, a1, b0)
            i += 2
        }
    }
    return h
}

// zetas are the values ζ^BitRev7(k) mod q for each index k, according to FIPS
// 203, Appendix A.
let zetas = ([FieldElement; 128]) { 1, 1729, 2580, 3289, 2642, 630, 1897, 848, 1062, 1919, 193, 797, 2786, 3260, 569, 1746, 296, 2447, 1339, 1476, 3046, 56, 2240, 1333, 1426, 2094, 535, 2882, 2393, 2879, 1974, 821, 289, 331, 3253, 1756, 1197, 2304, 2277, 2055, 650, 1977, 2513, 632, 2865, 33, 1320, 1915, 2319, 1435, 807, 452, 1438, 2868, 1534, 2402, 2647, 2617, 1481, 648, 2474, 3110, 1227, 910, 17, 2761, 583, 2649, 1637, 723, 2288, 1100, 1409, 2662, 3281, 233, 756, 2156, 3015, 3050, 1703, 1651, 2789, 1789, 1847, 952, 1461, 2687, 939, 2308, 2437, 2388, 733, 2337, 268, 641, 1584, 2298, 2037, 3220, 375, 2549, 2090, 1645, 1063, 319, 2773, 757, 2099, 561, 2466, 2594, 2804, 1092, 403, 1026, 1143, 2150, 2775, 886, 1722, 1212, 1874, 1029, 2110, 2935, 885, 2154 }

// ntt maps a ringElement to its nttElement representation.
// It implements NTT, according to FIPS 203, Algorithm 9.
function ntt(f: RingElement) -> NttElement {
    let mutable k = 1
    {
        let mutable len = 128
        while len >= 2 {
            {
                let mutable start = 0
                while start < 256 {
                    let zeta = zetas[k]
                    k += 1
                    let _mdef_3_0 = f[start..<start + len]
                    let _mdef_3_1 = f[start + len..<start + len + len]
                    let mutable f = _mdef_3_0
                    let mutable flen = _mdef_3_1
                    {
                        let mutable j = 0
                        while j < len {
                            let t = field_mul(zeta, flen[j])
                            flen[j] = field_sub(f[j], t)
                            f[j] = field_add(f[j], t)
                            j += 1
                        }
                    }
                    start += 2 * len
                }
            }
            len /= 2
        }
    }
    return f as NttElement
}

// inverse_ntt maps a nttElement back to the ringElement it represents.
// It implements NTT⁻¹, according to FIPS 203, Algorithm 10.
function inverse_ntt(mutable f: NttElement) -> RingElement {
    let mutable k = 127
    {
        let mutable len = 2
        while len <= 128 {
            {
                let mutable start = 0
                while start < 256 {
                    let zeta = zetas[k]
                    k -= 1
                    let _mdef_4_0 = f[start..<start + len]
                    let _mdef_4_1 = f[start + len..<start + len + len]
                    let mutable f = _mdef_4_0
                    let mutable flen = _mdef_4_1
                    {
                        let mutable j = 0
                        while j < len {
                            let t = f[j]
                            f[j] = field_add(t, flen[j])
                            flen[j] = field_mul_sub(zeta, flen[j], t)
                            j += 1
                        }
                    }
                    start += 2 * len
                }
            }
            len *= 2
        }
    }
    for i in 0..<f.length() {
        f[i] = field_mul(f[i], 3303)
    }
    return f as RingElement
}

// sample_ntt draws a uniformly random nttElement from a stream of uniformly
// random bytes generated by the XOF function, according to FIPS 203,
// Algorithm 7.
function sample_ntt(rho: [byte], ii: byte, jj: byte) -> NttElement {
    let mutable b = sha3::new_shake128()
    b.write(rho)
    b.write([ii, jj])
    let mutable a: NttElement = NttElement::zero()
    let mutable j: integer = 0
    let buf: [byte; 24] = ([byte; 24])::zero()
    let mutable off = buf.length()
    loop {
        if off >= buf.length() {
            b.read(buf[..])
            off = 0
        }
        let d1 = byteorder::le_uint16(buf[off..]) & 0b1111_1111_1111
        let d2 = byteorder::le_uint16(buf[off + 1..]) >> 4
        off += 3
        if d1 < Q {
            a[j] = d1 as FieldElement
            j += 1
        }
        if j >= a.length() {
            break
        }
        if d2 < Q {
            a[j] = d2 as FieldElement
            j += 1
        }
        if j >= a.length() {
            break
        }
    }
    return a
}
