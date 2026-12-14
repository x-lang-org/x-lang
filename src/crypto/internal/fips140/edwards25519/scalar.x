// Copyright (c) 2016 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/crypto/internal/fips140/edwards25519/scalar.go
module edwards25519

import crypto.internal.fips140deps.byteorder
import errors
import math.bits

// A Scalar is an integer modulo
// l = 2^252 + 27742317777372353535851937790883648493
// which is the prime order of the edwards25519 group.
// This type works similarly to math/big.Int, and all arguments and
// receivers are allowed to alias.
// The zero value is a valid zero element.
export struct Scalar {
    s: FiatScalarMontgomeryDomainFieldElement,
}

// new_scalar returns a new zero Scalar.
export function new_scalar() -> &Scalar {
    return &Scalar {}
}

// Scalar.multiply_add sets s = x * y + z mod l, and returns s. It is equivalent to
// using Multiply and then Add.
export function (mutable s: &Scalar).multiply_add(x: &Scalar, y: &Scalar, z: &Scalar) -> &Scalar {
    let z_copy = (&Scalar {}).set(z)
    return s.multiply(x, y).add(s, z_copy)
}

// Scalar.add sets s = x + y mod l, and returns s.
export function (mutable s: &Scalar).add(mutable x: &Scalar, mutable y: &Scalar) -> &Scalar {
    fiat_scalar_add(&s.s, &x.s, &y.s)
    return s
}

// Scalar.subtract sets s = x - y mod l, and returns s.
export function (mutable s: &Scalar).subtract(mutable x: &Scalar, mutable y: &Scalar) -> &Scalar {
    fiat_scalar_sub(&s.s, &x.s, &y.s)
    return s
}

// Scalar.negate sets s = -x mod l, and returns s.
export function (mutable s: &Scalar).negate(mutable x: &Scalar) -> &Scalar {
    fiat_scalar_opp(&s.s, &x.s)
    return s
}

// Scalar.multiply sets s = x * y mod l, and returns s.
export function (mutable s: &Scalar).multiply(mutable x: &Scalar, mutable y: &Scalar) -> &Scalar {
    fiat_scalar_mul(&s.s, &x.s, &y.s)
    return s
}

// Scalar.set sets s = x, and returns s.
export function (mutable s: &Scalar).set(x: &Scalar) -> &Scalar {
    *s = *x
    return s
}

// Scalar.set_uniform_bytes sets s = x mod l, where x is a 64-byte little-endian integer.
// If x is not of the right length, SetUniformBytes returns nil and an error,
// and the receiver is unchanged.
// SetUniformBytes can be used to set s to a uniformly distributed value given
// 64 uniformly distributed random bytes.
export function (mutable s: &Scalar).set_uniform_bytes(x: [byte]) -> (&Scalar, Error) {
    if x.length() != 64 {
        return (nil, errors::new("edwards25519: invalid SetUniformBytes input length"))
    }
    s.set_short_bytes(x[..<21])
    let mutable t = (&Scalar {}).set_short_bytes(x[21..<42])
    s.add(s, t.multiply(t, scalar_two168))
    t.set_short_bytes(x[42..])
    s.add(s, t.multiply(t, scalar_two336))
    return (s, nil)
}

// scalar_two168 and scalarTwo336 are 2^168 and 2^336 modulo l, encoded as a
// fiatScalarMontgomeryDomainFieldElement, which is a little-endian 4-limb value
// in the 2^256 Montgomery domain.
let scalar_two168 = &Scalar { s: ([uint64; 4]) { 0x5b8ab432eac74798, 0x38afddd6de59d5d7, 0xa2c131b399411b7c, 0x6329a7ed9ce5a30 } }

let scalar_two336 = &Scalar { s: ([uint64; 4]) { 0xbd3d108e2b35ecc5, 0x5c3a3718bdf9c90b, 0x63aa97a331b4f2ee, 0x3d217f5be65cb5c } }

// Scalar.set_short_bytes sets s = x mod l, where x is a little-endian integer shorter
// than 32 bytes.
function (mutable s: &Scalar).set_short_bytes(x: [byte]) -> &Scalar {
    if x.length() >= 32 {
        panic("edwards25519: internal error: setShortBytes called with a long string")
    }
    let mutable buf: [byte; 32] = ([byte; 32])::zero()
    buf[..].copy_from(x)
    fiat_scalar_from_bytes((&s.s) as &[uint64; 4], &buf)
    fiat_scalar_to_montgomery(&s.s, (&s.s) as &FiatScalarNonMontgomeryDomainFieldElement)
    return s
}

// Scalar.set_canonical_bytes sets s = x, where x is a 32-byte little-endian encoding of
// s, and returns s. If x is not a canonical encoding of s, SetCanonicalBytes
// returns nil and an error, and the receiver is unchanged.
export function (mutable s: &Scalar).set_canonical_bytes(x: [byte]) -> (&Scalar, Error) {
    if x.length() != 32 {
        return (nil, errors::new("invalid scalar length"))
    }
    if not is_reduced(x) {
        return (nil, errors::new("invalid scalar encoding"))
    }
    fiat_scalar_from_bytes((&s.s) as &[uint64; 4], x as &[byte; 32])
    fiat_scalar_to_montgomery(&s.s, (&s.s) as &FiatScalarNonMontgomeryDomainFieldElement)
    return (s, nil)
}

// scalar_minus_one_bytes is l - 1 in little endian.
let scalar_minus_one_bytes = ([byte; 32]) { 236, 211, 245, 92, 26, 99, 18, 88, 214, 156, 247, 162, 222, 249, 222, 20, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 16 }

// is_reduced returns whether the given scalar in 32-byte little endian encoded
// form is reduced modulo l.
function is_reduced(s: [byte]) -> boolean {
    if s.length() != 32 {
        return false
    }
    let s0 = byteorder::le_uint64(s[..<8])
    let s1 = byteorder::le_uint64(s[8..<16])
    let s2 = byteorder::le_uint64(s[16..<24])
    let s3 = byteorder::le_uint64(s[24..])
    let l0 = byteorder::le_uint64(scalar_minus_one_bytes[..<8])
    let l1 = byteorder::le_uint64(scalar_minus_one_bytes[8..<16])
    let l2 = byteorder::le_uint64(scalar_minus_one_bytes[16..<24])
    let l3 = byteorder::le_uint64(scalar_minus_one_bytes[24..])
    let (_, mutable b) = bits::sub64(l0, s0, 0)
    (_, b) = bits::sub64(l1, s1, b)
    (_, b) = bits::sub64(l2, s2, b)
    (_, b) = bits::sub64(l3, s3, b)
    return b == 0
}

// Scalar.set_bytes_with_clamping applies the buffer pruning described in RFC 8032,
// Section 5.1.5 (also known as clamping) and sets s to the result. The input
// must be 32 bytes, and it is not modified. If x is not of the right length,
// SetBytesWithClamping returns nil and an error, and the receiver is unchanged.
// Note that since Scalar values are always reduced modulo the prime order of
// the curve, the resulting value will not preserve any of the cofactor-clearing
// properties that clamping is meant to provide. It will however work as
// expected as long as it is applied to points on the prime order subgroup, like
// in Ed25519. In fact, it is lost to history why RFC 8032 adopted the
// irrelevant RFC 7748 clamping, but it is now required for compatibility.
export function (mutable s: &Scalar).set_bytes_with_clamping(x: [byte]) -> (&Scalar, Error) {
    if x.length() != 32 {
        return (nil, errors::new("edwards25519: invalid SetBytesWithClamping input length"))
    }
    let mutable wide_bytes: [byte; 64] = ([byte; 64])::zero()
    wide_bytes[..].copy_from(x[..])
    wide_bytes[0] &= 248
    wide_bytes[31] &= 63
    wide_bytes[31] |= 64
    return s.set_uniform_bytes(wide_bytes[..])
}

// Scalar.bytes returns the canonical 32-byte little-endian encoding of s.
export function (mutable s: &Scalar).bytes() -> [byte] {
    let mutable encoded: [byte; 32] = ([byte; 32])::zero()
    return s.bytes_inner(&encoded)
}

function (mutable s: &Scalar).bytes_inner(out: &[byte; 32]) -> [byte] {
    let mutable ss: FiatScalarNonMontgomeryDomainFieldElement = FiatScalarNonMontgomeryDomainFieldElement::zero()
    fiat_scalar_from_montgomery(&ss, &s.s)
    fiat_scalar_to_bytes(out, (&ss) as &[uint64; 4])
    return out[..]
}

// Scalar.equal returns 1 if s and t are equal, and 0 otherwise.
export function (mutable s: &Scalar).equal(mutable t: &Scalar) -> integer {
    let mutable diff: FiatScalarMontgomeryDomainFieldElement = FiatScalarMontgomeryDomainFieldElement::zero()
    fiat_scalar_sub(&diff, &s.s, &t.s)
    let mutable nonzero: uint64 = 0
    fiat_scalar_nonzero(&nonzero, (&diff) as &[uint64; 4])
    nonzero |= nonzero >> 32
    nonzero |= nonzero >> 16
    nonzero |= nonzero >> 8
    nonzero |= nonzero >> 4
    nonzero |= nonzero >> 2
    nonzero |= nonzero >> 1
    return ((~nonzero) as integer) & 1
}

// Scalar.non_adjacent_form computes a width-w non-adjacent form for this scalar.
// w must be between 2 and 8, or nonAdjacentForm will panic.
function (mutable s: &Scalar).non_adjacent_form(w: uint) -> [int8; 256] {
    let b = s.bytes()
    if b[31] > 127 {
        panic("scalar has high bit set illegally")
    }
    if w < 2 {
        panic("w must be at least 2 by the definition of NAF")
    } else if w > 8 {
        panic("NAF digits must fit in int8")
    }
    let mutable naf: [int8; 256] = ([int8; 256])::zero()
    let mutable digits: [uint64; 5] = ([uint64; 5])::zero()
    {
        let mutable i = 0
        while i < 4 {
            digits[i] = byteorder::le_uint64(b[i * 8..])
            i += 1
        }
    }
    let width = (1 << w) as uint64
    let window_mask = (width - 1) as uint64
    let mutable pos = 0 as uint
    let mutable carry = 0 as uint64
    while pos < 256 {
        let index_u64 = pos / 64
        let index_bit = pos % 64
        let mutable bit_buf: uint64 = 0
        if index_bit < 64 - w {
            bit_buf = digits[index_u64] >> index_bit
        } else {
            bit_buf = (digits[index_u64] >> index_bit) | (digits[1 + index_u64] << (64 - index_bit))
        }
        let window = carry + (bit_buf & window_mask)
        if window & 1 == 0 {
            pos += 1
            continue
        }
        if window < width / 2 {
            carry = 0
            naf[pos] = window as int8
        } else {
            carry = 1
            naf[pos] = (window as int8) - (width as int8)
        }
        pos += w
    }
    return naf
}

function (mutable s: &Scalar).signed_radix16() -> [int8; 64] {
    let b = s.bytes()
    if b[31] > 127 {
        panic("scalar has high bit set illegally")
    }
    let mutable digits: [int8; 64] = ([int8; 64])::zero()
    {
        let mutable i = 0
        while i < 32 {
            digits[2 * i] = (b[i] & 15) as int8
            digits[2 * i + 1] = ((b[i] >> 4) & 15) as int8
            i += 1
        }
    }
    {
        let mutable i = 0
        while i < 63 {
            let carry = (digits[i] + 8) >> 4
            digits[i] -= carry << 4
            digits[i + 1] += carry
            i += 1
        }
    }
    return digits
}
