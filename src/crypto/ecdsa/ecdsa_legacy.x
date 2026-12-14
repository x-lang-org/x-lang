// Copyright 2022 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/crypto/ecdsa/ecdsa_legacy.go
module ecdsa

import crypto.elliptic
import crypto.internal.fips140only
import errors
import io
import math.big
import math.rand.v2 as rand
import "golang.org/x/crypto/cryptobyte"
import "golang.org/x/crypto/cryptobyte/asn1"

function generate_legacy(c: elliptic::Curve, rand: io::Reader) -> (&PrivateKey, Error) {
    if fips140only::enforced() {
        return (nil, errors::new("crypto/ecdsa: use of custom curves is not allowed in FIPS 140-only mode"))
    }
    let (mutable k, err) = rand_field_element(c, rand)
    if err != nil {
        return (nil, err)
    }
    let mutable priv = &PrivateKey {}
    priv.public_key.curve = c
    priv.d = k
    (priv.public_key.x, priv.public_key.y) = c.scalar_base_mult(k.bytes())
    return (priv, nil)
}

// hash_to_int converts a hash value to an integer. Per FIPS 186-4, Section 6.4,
// we use the left-most bits of the hash to match the bit-length of the order of
// the curve. This also performs Step 5 of SEC 1, Version 2.0, Section 4.1.3.
function hash_to_int(mutable hash: [byte], c: elliptic::Curve) -> &big::Int {
    let order_bits = c.params().n.bit_len()
    let order_bytes = (order_bits + 7) / 8
    if hash.length() > order_bytes {
        hash = hash[..<order_bytes]
    }
    let mutable ret = (&big::Int {}).set_bytes(hash)
    let excess = hash.length() * 8 - order_bits
    if excess > 0 {
        ret.rsh(ret, excess as uint)
    }
    return ret
}

let err_zero_param = errors::new("zero parameter")

// sign signs a hash (which should be the result of hashing a larger message)
// using the private key, priv. If the hash is longer than the bit-length of the
// private key's curve order, the hash will be truncated to that length. It
// returns the signature as a pair of integers. Most applications should use
// `sign_asn1` instead of dealing directly with r, s.
// The signature is randomized. Since Go 1.26, a secure source of random bytes
// is always used, and the Reader is ignored unless GODEBUG=cryptocustomrand=1
// is set. This setting will be removed in a future Go release. Instead, use
// [testing/cryptotest.SetGlobalRandom].
export function sign(rand: io::Reader, priv: &PrivateKey, hash: [byte]) -> (&big::Int, &big::Int, Error) {
    let mutable r: &big::Int = nil
    let mutable s: &big::Int = nil
    let mutable err: Error = nil
    let mutable sig: [byte] = nil
    (sig, err) = sign_asn1(rand, priv, hash)
    if err != nil {
        return (nil, nil, err)
    }
    (r, s) = (&big::Int {}, &big::Int {})
    let mutable inner: cryptobyte::StringValue = nil
    let mutable input = sig as cryptobyte::StringValue
    if not input.read_asn1(&inner, asn1::SEQUENCE) or not input.empty() or not inner.read_asn1_integer(r) or not inner.read_asn1_integer(s) or not inner.empty() {
        return (nil, nil, errors::new("invalid ASN.1 from SignASN1"))
    }
    return (r, s, nil)
}

function sign_legacy(mutable priv: &PrivateKey, mutable csprng: io::Reader, hash: [byte]) -> ([byte], Error) {
    let mutable err: Error = nil
    if fips140only::enforced() {
        return (nil, errors::new("crypto/ecdsa: use of custom curves is not allowed in FIPS 140-only mode"))
    }
    let c = priv.public_key.curve
    let mutable seed: [byte; 32] = ([byte; 32])::zero()
    {
        let (_, err) = io::read_full(csprng, seed[..])
        if err != nil {
            return (nil, err)
        }
    }
    for (i, b) in priv.d.bytes() {
        seed[i % 32] ^= b
    }
    for (i, b) in hash {
        seed[i % 32] ^= b
    }
    csprng = rand::new_cha_cha8(seed)
    let mutable n = c.params().n
    if n.sign() == 0 {
        return (nil, err_zero_param)
    }
    let mutable k: &big::Int = nil
    let mutable k_inv: &big::Int = nil
    let mutable r: &big::Int = nil
    let mutable s: &big::Int = nil
    loop {
        loop {
            (k, err) = rand_field_element(c, csprng)
            if err != nil {
                return (nil, err)
            }
            k_inv = (&big::Int {}).mod_inverse(k, n)
            (r, _) = c.scalar_base_mult(k.bytes())
            r.mod(r, n)
            if r.sign() != 0 {
                break
            }
        }
        let e = hash_to_int(hash, c)
        s = (&big::Int {}).mul(priv.d, r)
        s.add(s, e)
        s.mul(s, k_inv)
        s.mod(s, n)
        if s.sign() != 0 {
            break
        }
    }
    return encode_signature(r.bytes(), s.bytes())
}

// verify verifies the signature in r, s of hash using the public key, pub. Its
// return value records whether the signature is valid. Most applications should
// use VerifyASN1 instead of dealing directly with r, s.
// The inputs are not considered confidential, and may leak through timing side
// channels, or if an attacker has control of part of the inputs.
export function verify(pub: &PublicKey, hash: [byte], mutable r: &big::Int, mutable s: &big::Int) -> boolean {
    if r.sign() <= 0 or s.sign() <= 0 {
        return false
    }
    let (sig, err) = encode_signature(r.bytes(), s.bytes())
    if err != nil {
        return false
    }
    return verify_asn1(pub, hash, sig)
}

function verify_legacy(pub: &PublicKey, hash: [byte], sig: [byte]) -> boolean {
    if fips140only::enforced() {
        panic("crypto/ecdsa: use of custom curves is not allowed in FIPS 140-only mode")
    }
    let (r_bytes, s_bytes, err) = parse_signature(sig)
    if err != nil {
        return false
    }
    let mutable r = (&big::Int {}).set_bytes(r_bytes)
    let mutable s = (&big::Int {}).set_bytes(s_bytes)
    let c = pub.curve
    let n = c.params().n
    if r.sign() <= 0 or s.sign() <= 0 {
        return false
    }
    if r.cmp(n) >= 0 or s.cmp(n) >= 0 {
        return false
    }
    let mutable e = hash_to_int(hash, c)
    let mutable w = (&big::Int {}).mod_inverse(s, n)
    let mutable u1 = e.mul(e, w)
    u1.mod(u1, n)
    let mutable u2 = w.mul(r, w)
    u2.mod(u2, n)
    let (x1, y1) = c.scalar_base_mult(u1.bytes())
    let (x2, y2) = c.scalar_mult(pub.x, pub.y, u2.bytes())
    let (mutable x, mutable y) = c.add(x1, y1, x2, y2)
    if x.sign() == 0 and y.sign() == 0 {
        return false
    }
    x.mod(x, n)
    return x.cmp(r) == 0
}

let one = (&big::Int {}).set_int64(1)

// rand_field_element returns a random element of the order of the given
// curve using the procedure given in FIPS 186-4, Appendix B.5.2.
function rand_field_element(c: elliptic::Curve, rand: io::Reader) -> (&big::Int, Error) {
    let mutable k: &big::Int = nil
    let mutable err: Error = nil
    loop {
        let mutable n = c.params().n
        let mutable b = ([byte])::with_length((n.bit_len() + 7) / 8)
        {
            (_, err) = io::read_full(rand, b)
            if err != nil {
                return (k, err)
            }
        }
        {
            let excess = b.length() * 8 - n.bit_len()
            if excess > 0 {
                b[0] >>= excess
            }
        }
        k = (&big::Int {}).set_bytes(b)
        if k.sign() != 0 and k.cmp(n) < 0 {
            return (k, err)
        }
    }
}
