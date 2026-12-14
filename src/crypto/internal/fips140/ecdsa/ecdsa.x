// Copyright 2024 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/crypto/internal/fips140/ecdsa/ecdsa.go
module ecdsa

import bytes
import crypto.internal.fips140
import crypto.internal.fips140.bigmod
import crypto.internal.fips140.drbg
import crypto.internal.fips140.nistec
import errors
import hash
import io
import math.bits
import sync
import unsafe as _

export struct PrivateKey {
    pub: PublicKey,
    d: [byte],
}

export function (priv: &PrivateKey).bytes() -> [byte] {
    return priv.d
}

export function (mutable priv: &PrivateKey).public_key() -> &PublicKey {
    return &priv.pub
}

export struct PublicKey {
    curve: CurveID,
    q: [byte],
}

export function (pub: &PublicKey).bytes() -> [byte] {
    return pub.q
}

type CurveID = string

const P224: CurveID = "P-224"

const P256: CurveID = "P-256"

const P384: CurveID = "P-384"

const P521: CurveID = "P-521"

export struct Curve<P: Point<P>> {
    curve: CurveID,
    new_point: () -> P,
    ord_inverse: (&[uint64; 4]) -> unit,
    export n: &bigmod::Modulus,
    n_minus2: [byte],
}

// Point is a generic constraint for the [nistec] Point types.
export interface Point<P> {
    // satisfies: &nistec::P224Point | &nistec::P256Point | &nistec::P384Point | &nistec::P521Point
    function bytes() -> [byte]
    function bytes_x() -> ([byte], Error)
    function set_bytes(_: [byte]) -> (P, Error)
    function scalar_mult(_: P, _: [byte]) -> (P, Error)
    function scalar_base_mult(_: [byte]) -> (P, Error)
    function add(p1: P, p2: P) -> P
}

function precompute_params<P: Point<P>>(mutable c: &Curve<P>, order: [byte]) {
    let mutable err: Error = nil
    (c.n, err) = bigmod::new_modulus(order)
    if err != nil {
        panic(err)
    }
    let (two, _) = bigmod::new_nat().set_bytes([2], c.n)
    c.n_minus2 = bigmod::new_nat().expand_for(c.n).sub(two, c.n).bytes(c.n)
}

//go:linkname p224 crypto/internal/fips140/ecdsa.P224
export function p224() -> &Curve<&nistec::P224Point> {
    return p224_inner()
}

//go:linkname p224_inner crypto/internal/fips140/ecdsa._P224
let p224_inner = sync::once_value(function() -> &Curve<&nistec::P224Point> {
    let c = &Curve<&nistec::P224Point> { curve: P224, new_point: nistec::new_p224_point }
    precompute_params(c, p224_order)
    return c
})

//go:linkname p224_order crypto/internal/fips140/ecdsa.p224Order
let p224_order: [byte] = [
    0xff, 0xff, 0xff, 0xff, 0xff, 0xff, 0xff, 0xff, 0xff, 0xff, 0xff, 0xff, 0xff, 0xff, 0x16,
    0xa2, 0xe0, 0xb8, 0xf0, 0x3e, 0x13, 0xdd, 0x29, 0x45, 0x5c, 0x5c, 0x2a, 0x3d
]

//go:linkname p256 crypto/internal/fips140/ecdsa.P256
export function p256() -> &Curve<&nistec::P256Point> {
    return p256_inner()
}

//go:linkname p256_inner crypto/internal/fips140/ecdsa._P256
let p256_inner = sync::once_value(function() -> &Curve<&nistec::P256Point> {
    let c = &Curve<&nistec::P256Point> { curve: P256, new_point: nistec::new_p256_point, ord_inverse: nistec::p256_ord_inverse }
    precompute_params(c, p256_order)
    return c
})

//go:linkname p256_order crypto/internal/fips140/ecdsa.p256Order
let p256_order: [byte] = [
    0xff, 0xff, 0xff, 0xff, 0x00, 0x00, 0x00, 0x00, 0xff, 0xff, 0xff, 0xff, 0xff, 0xff, 0xff,
    0xff, 0xbc, 0xe6, 0xfa, 0xad, 0xa7, 0x17, 0x9e, 0x84, 0xf3, 0xb9, 0xca, 0xc2, 0xfc, 0x63,
    0x25, 0x51
]

//go:linkname p384 crypto/internal/fips140/ecdsa.P384
export function p384() -> &Curve<&nistec::P384Point> {
    return p384_inner()
}

//go:linkname p384_inner crypto/internal/fips140/ecdsa._P384
let p384_inner = sync::once_value(function() -> &Curve<&nistec::P384Point> {
    let c = &Curve<&nistec::P384Point> { curve: P384, new_point: nistec::new_p384_point }
    precompute_params(c, p384_order)
    return c
})

//go:linkname p384_order crypto/internal/fips140/ecdsa.p384Order
let p384_order: [byte] = [
    0xff, 0xff, 0xff, 0xff, 0xff, 0xff, 0xff, 0xff, 0xff, 0xff, 0xff, 0xff, 0xff, 0xff, 0xff,
    0xff, 0xff, 0xff, 0xff, 0xff, 0xff, 0xff, 0xff, 0xff, 0xc7, 0x63, 0x4d, 0x81, 0xf4, 0x37,
    0x2d, 0xdf, 0x58, 0x1a, 0x0d, 0xb2, 0x48, 0xb0, 0xa7, 0x7a, 0xec, 0xec, 0x19, 0x6a, 0xcc,
    0xc5, 0x29, 0x73
]

//go:linkname p521 crypto/internal/fips140/ecdsa.P521
export function p521() -> &Curve<&nistec::P521Point> {
    return p521_inner()
}

//go:linkname p521_inner crypto/internal/fips140/ecdsa._P521
let p521_inner = sync::once_value(function() -> &Curve<&nistec::P521Point> {
    let c = &Curve<&nistec::P521Point> { curve: P521, new_point: nistec::new_p521_point }
    precompute_params(c, p521_order)
    return c
})

//go:linkname p521_order crypto/internal/fips140/ecdsa.p521Order
let p521_order: [byte] = [
    0x01, 0xff, 0xff, 0xff, 0xff, 0xff, 0xff, 0xff, 0xff, 0xff, 0xff, 0xff, 0xff, 0xff, 0xff,
    0xff, 0xff, 0xff, 0xff, 0xff, 0xff, 0xff, 0xff, 0xff, 0xff, 0xff, 0xff, 0xff, 0xff, 0xff,
    0xff, 0xff, 0xff, 0xfa, 0x51, 0x86, 0x87, 0x83, 0xbf, 0x2f, 0x96, 0x6b, 0x7f, 0xcc, 0x01,
    0x48, 0xf7, 0x09, 0xa5, 0xd0, 0x3b, 0xb5, 0xc9, 0xb8, 0x89, 0x9c, 0x47, 0xae, 0xbb, 0x6f,
    0xb7, 0x1e, 0x91, 0x38, 0x64, 0x09
]

// new_private_key creates a new ECDSA private key from the given D and Q byte
// slices. D must be the fixed-length big-endian encoding of the private scalar,
// and Q must be the compressed or uncompressed encoding of the public point.
export function new_private_key<P: Point<P>>(mutable c: &Curve<P>, d_1: [byte], q: [byte]) -> (&PrivateKey, Error) {
    fips_self_test()
    fips140::record_approved()
    let (pub, mutable err) = new_public_key(c, q)
    if err != nil {
        return (nil, err)
    }
    if d_1.length() != c.n.size() {
        return (nil, errors::new("ecdsa: invalid private key length"))
    }
    let mutable d: &bigmod::Nat = nil
    (d, err) = bigmod::new_nat().set_bytes(d_1, c.n)
    if err != nil {
        return (nil, err)
    }
    if d.is_zero() == 1 {
        return (nil, errors::new("ecdsa: private key is zero"))
    }
    let priv = &PrivateKey { pub: *pub, d: d.bytes(c.n) }
    return (priv, nil)
}

// new_public_key creates a new ECDSA public key from the given Q byte slice.
// Q must be the compressed or uncompressed encoding of the public point.
export function new_public_key<P: Point<P>>(c: &Curve<P>, q: [byte]) -> (&PublicKey, Error) {
    if q.length() < 1 or q[0] == 0 {
        return (nil, errors::new("ecdsa: invalid public key encoding"))
    }
    let (_, err) = c.new_point().set_bytes(q)
    if err != nil {
        return (nil, err)
    }
    return (&PublicKey { curve: c.curve, q: q }, nil)
}

// generate_key generates a new ECDSA private key pair for the specified curve.
export function generate_key<P: Point<P>>(c: &Curve<P>, rand: io::Reader) -> (&PrivateKey, Error) {
    fips_self_test()
    fips140::record_approved()
    let (mutable k, q, err) = random_point(c, function(b: [byte]) -> Error {
        return drbg::read_with_reader(rand, b)
    })
    if err != nil {
        return (nil, err)
    }
    let priv = &PrivateKey { pub: PublicKey { curve: c.curve, q: q.bytes() }, d: k.bytes(c.n) }
    fips_pct(c, priv)
    return (priv, nil)
}

// random_point returns a random scalar and the corresponding point using a
// procedure equivalent to FIPS 186-5, Appendix A.2.2 (ECDSA Key Pair Generation
// by Rejection Sampling) and to Appendix A.3.2 (Per-Message Secret Number
// Generation of Private Keys by Rejection Sampling) or Appendix A.3.3
// (Per-Message Secret Number Generation for Deterministic ECDSA) followed by
// Step 5 of Section 6.4.1.
function random_point<P: Point<P>>(mutable c: &Curve<P>, generate: ([byte]) -> Error) -> (&bigmod::Nat, P, Error) {
    loop {
        let mutable b = ([byte])::with_length(c.n.size())
        {
            let err = generate(b)
            if err != nil {
                return (nil, nil, err)
            }
        }
        {
            let excess = b.length() * 8 - c.n.bit_len()
            if excess > 0 {
                if c.curve != P521 {
                    panic("ecdsa: internal error: unexpectedly masking off bits")
                }
                b = right_shift(b, excess)
            }
        }
        {
            let (mutable k, err) = bigmod::new_nat().set_bytes(b, c.n)
            if err == nil and k.is_zero() == 0 {
                let (p, err) = c.new_point().scalar_base_mult(k.bytes(c.n))
                return (k, p, err)
            }
        }
        if testing_only_rejection_sampling_looped != nil {
            testing_only_rejection_sampling_looped()
        }
    }
}

//go:linkname testing_only_rejection_sampling_looped crypto/internal/fips140/ecdsa.testingOnlyRejectionSamplingLooped
// testing_only_rejection_sampling_looped is called when rejection sampling in
// randomPoint rejects a candidate for being higher than the modulus.
let mutable testing_only_rejection_sampling_looped: () -> unit

// Signature is an ECDSA signature, where r and s are represented as big-endian
// byte slices of the same length as the curve order.
export struct Signature {
    export r: [byte],
    export s: [byte],
}

// sign signs a hash (which should be the result of hashing a larger message with
// the hash function H) using the private key, priv. If the hash is longer than
// the bit-length of the private key's curve order, the hash will be truncated
// to that length.
export function sign<P: Point<P>, H: hash::Hash>(c: &Curve<P>, h: () -> H, priv: &PrivateKey, rand: io::Reader, hash: [byte]) -> (&Signature, Error) {
    if priv.pub.curve != c.curve {
        return (nil, errors::new("ecdsa: private key does not match curve"))
    }
    if hash.length() == 0 {
        return (nil, errors::new("ecdsa: hash cannot be empty"))
    }
    fips140::record_approved()
    fips_self_test()
    let z = ([byte])::with_length(priv.d.length())
    {
        let err = drbg::read_with_reader(rand, z)
        if err != nil {
            return (nil, err)
        }
    }
    let drbg = new_drbg(h, z, nil, BlockAlignedPersonalizationString { priv.d, bits2octets(c, hash) })
    return sign_inner(c, priv, drbg, hash)
}

// sign_deterministic signs a hash (which shall be the result of hashing a
// larger message with the hash function H) using the private key, priv. If the
// hash is longer than the bit-length of the private key's curve order, the hash
// will be truncated to that length. This applies Deterministic ECDSA as
// specified in FIPS 186-5 and RFC 6979.
export function sign_deterministic<P: Point<P>, H: hash::Hash>(c: &Curve<P>, h: () -> H, priv: &PrivateKey, hash: [byte]) -> (&Signature, Error) {
    if priv.pub.curve != c.curve {
        return (nil, errors::new("ecdsa: private key does not match curve"))
    }
    if hash.length() == 0 {
        return (nil, errors::new("ecdsa: hash cannot be empty"))
    }
    fips140::record_approved()
    fips_self_test_deterministic()
    let drbg = new_drbg(h, priv.d, bits2octets(c, hash), nil)
    return sign_inner(c, priv, drbg, hash)
}

// bits2octets as specified in FIPS 186-5, Appendix B.2.4 or RFC 6979,
// Section 2.3.4. See RFC 6979, Section 3.5 for the rationale.
function bits2octets<P: Point<P>>(c: &Curve<P>, hash: [byte]) -> [byte] {
    let mutable e = bigmod::new_nat()
    hash_to_nat(c, e, hash)
    return e.bytes(c.n)
}

function sign_generic<P: Point<P>>(c: &Curve<P>, priv: &PrivateKey, mutable drbg: &HmacDRBG, hash: [byte]) -> (&Signature, Error) {
    let (k, r_1, mutable err) = random_point(c, function(b: [byte]) -> Error {
        drbg.generate(b)
        return nil
    })
    if err != nil {
        return (nil, err)
    }
    let k_inv = bigmod::new_nat()
    inverse(c, k_inv, k)
    let mutable rx: [byte] = nil
    (rx, err) = r_1.bytes_x()
    if err != nil {
        return (nil, err)
    }
    let mutable r: &bigmod::Nat = nil
    (r, err) = bigmod::new_nat().set_overflowing_bytes(rx, c.n)
    if err != nil {
        return (nil, err)
    }
    if r.is_zero() == 1 {
        return (nil, errors::new("ecdsa: internal error: r is zero"))
    }
    let e = bigmod::new_nat()
    hash_to_nat(c, e, hash)
    let mutable s: &bigmod::Nat = nil
    (s, err) = bigmod::new_nat().set_bytes(priv.d, c.n)
    if err != nil {
        return (nil, err)
    }
    s.mul(r, c.n)
    s.add(e, c.n)
    s.mul(k_inv, c.n)
    if s.is_zero() == 1 {
        return (nil, errors::new("ecdsa: internal error: s is zero"))
    }
    return (&Signature { r: r.bytes(c.n), s: s.bytes(c.n) }, nil)
}

// inverse sets kInv to the inverse of k modulo the order of the curve.
function inverse<P: Point<P>>(c: &Curve<P>, mutable k_inv: &bigmod::Nat, mutable k: &bigmod::Nat) {
    if c.ord_inverse != nil and bits::UINT_SIZE == 64 {
        {
            let kb = k.bits()
            if kb.length() == 4 {
                let mutable k64 = ([uint64; 4]) { kb[0] as uint64, kb[1] as uint64, kb[2] as uint64, kb[3] as uint64 }
                c.ord_inverse(&k64)
                k_inv.set_bits([k64[0] as uint, k64[1] as uint, k64[2] as uint, k64[3] as uint])
                return
            }
        }
    }
    k_inv.exp(k, c.n_minus2, c.n)
}

// hash_to_nat sets e to the left-most bits of hash, according to
// FIPS 186-5, Section 6.4.1, point 2 and Section 6.4.2, point 3.
function hash_to_nat<P: Point<P>>(mutable c: &Curve<P>, mutable e: &bigmod::Nat, mutable hash: [byte]) {
    {
        let size = c.n.size()
        if hash.length() >= size {
            hash = hash[..<size]
            {
                let excess = hash.length() * 8 - c.n.bit_len()
                if excess > 0 {
                    hash = right_shift(hash, excess)
                }
            }
        }
    }
    let (_, err) = e.set_overflowing_bytes(hash, c.n)
    if err != nil {
        panic("ecdsa: internal error: truncated hash is too long")
    }
}

//go:linkname right_shift crypto/internal/fips140/ecdsa.rightShift
// right_shift implements the right shift necessary for bits2int, which takes the
// leftmost bits of either the hash or HMAC_DRBG output.
// Note how taking the rightmost bits would have been as easy as masking the
// first byte, but we can't have nice things.
function right_shift(mutable b: [byte], shift: integer) -> [byte] {
    if shift <= 0 or shift >= 8 {
        panic("ecdsa: internal error: shift can only be by 1 to 7 bits")
    }
    b = bytes::clone(b)
    {
        let mutable i = b.length() - 1
        while i >= 0 {
            b[i] >>= shift
            if i > 0 {
                b[i] |= b[i - 1] << (8 - shift)
            }
            i -= 1
        }
    }
    return b
}

// verify verifies the signature, sig, of hash (which should be the result of
// hashing a larger message) using the public key, pub. If the hash is longer
// than the bit-length of the private key's curve order, the hash will be
// truncated to that length.
// The inputs are not considered confidential, and may leak through timing side
// channels, or if an attacker has control of part of the inputs.
export function verify<P: Point<P>>(c: &Curve<P>, pub: &PublicKey, hash: [byte], sig: &Signature) -> Error {
    if pub.curve != c.curve {
        return errors::new("ecdsa: public key does not match curve")
    }
    if hash.length() == 0 {
        return errors::new("ecdsa: hash cannot be empty")
    }
    fips140::record_approved()
    fips_self_test()
    return verify_inner(c, pub, hash, sig)
}

function verify_generic<P: Point<P>>(c: &Curve<P>, pub: &PublicKey, hash: [byte], sig: &Signature) -> Error {
    let (q, mutable err) = c.new_point().set_bytes(pub.q)
    if err != nil {
        return err
    }
    let mutable r: &bigmod::Nat = nil
    (r, err) = bigmod::new_nat().set_bytes(sig.r, c.n)
    if err != nil {
        return err
    }
    if r.is_zero() == 1 {
        return errors::new("ecdsa: invalid signature: r is zero")
    }
    let mutable s: &bigmod::Nat = nil
    (s, err) = bigmod::new_nat().set_bytes(sig.s, c.n)
    if err != nil {
        return err
    }
    if s.is_zero() == 1 {
        return errors::new("ecdsa: invalid signature: s is zero")
    }
    let mutable e = bigmod::new_nat()
    hash_to_nat(c, e, hash)
    let mutable w = bigmod::new_nat()
    inverse(c, w, s)
    let mutable p1: P = P::zero()
    (p1, err) = c.new_point().scalar_base_mult(e.mul(w, c.n).bytes(c.n))
    if err != nil {
        return err
    }
    let mutable p2: P = P::zero()
    (p2, err) = q.scalar_mult(q, w.mul(r, c.n).bytes(c.n))
    if err != nil {
        return err
    }
    let mutable rx: [byte] = nil
    (rx, err) = p1.add(p1, p2).bytes_x()
    if err != nil {
        return err
    }
    let mutable v: &bigmod::Nat = nil
    (v, err) = bigmod::new_nat().set_overflowing_bytes(rx, c.n)
    if err != nil {
        return err
    }
    if v.equal(r) != 1 {
        return errors::new("ecdsa: signature did not verify")
    }
    return nil
}
