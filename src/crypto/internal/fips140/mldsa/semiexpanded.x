// Copyright 2025 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/crypto/internal/fips140/mldsa/semiexpanded.go
module mldsa

import crypto.internal.fips140.drbg
import errors
import math.bits

function semi_expanded_priv_key_size(p: Parameters) -> integer {
    let k = p.k
    let l = p.l
    let η_bitlen = bits::len(p.η as uint) + 1
    return 32 + 32 + 64 + l * N * η_bitlen / 8 + k * N * η_bitlen / 8 + k * N * 13 / 8
}

// testing_only_new_private_key_from_semi_expanded creates a PrivateKey from a
// semi-expanded private key encoding, for testing purposes. It rejects
// inconsistent keys.
// `PrivateKey.bytes` must NOT be called on the resulting key, as it will
// produce a random value.
export function testing_only_new_private_key_from_semi_expanded(sk: [byte]) -> (&PrivateKey, Error) {
    let mutable p = Parameters {}
    when sk.length() is {
        semi_expanded_priv_key_size(params44) => {
            p = params44
        }
        semi_expanded_priv_key_size(params65) => {
            p = params65
        }
        semi_expanded_priv_key_size(params87) => {
            p = params87
        }
        _ => {
            return (nil, errors::new("mldsa: invalid semi-expanded private key size"))
        }
    }
    let k = p.k
    let l = p.l
    let (ρ, k_1, tr, s1, s2, t0, err) = sk_decode(sk, p)
    if err != nil {
        return (nil, err)
    }
    let mutable priv = &PrivateKey { pub: PublicKey { p: p } }
    priv.k = k_1
    priv.pub.tr = tr
    let a = priv.a[..<k * l]
    compute_matrix_a(a, ρ[..], p)
    for r in 0..<l {
        priv.s1[r] = ntt(s1[r])
    }
    for r in 0..<k {
        priv.s2[r] = ntt(s2[r])
    }
    for r in 0..<k {
        priv.t0[r] = ntt(t0[r])
    }
    drbg::read(priv.seed[..])
    let mutable t1 = ([[uint16; 256]])::with_length_and_capacity(k, MAX_K)
    for i in 0..<k {
        let mutable t_hat = priv.s2[i]
        for j in 0..<l {
            t_hat = poly_add(t_hat, ntt_mul(a[i * l + j], priv.s1[j]))
        }
        let t = inverse_ntt(t_hat)
        for j in 0..<N {
            let (r1, r0) = power2_round(t[j])
            t1[i][j] = r1
            if r0 != t0[i][j] {
                return (nil, errors::new("mldsa: semi-expanded private key inconsistent with t0"))
            }
        }
    }
    let pk = pk_encode(priv.pub.raw[..<0], ρ[..], t1, p)
    if compute_public_key_hash(pk) != tr {
        return (nil, errors::new("mldsa: semi-expanded private key inconsistent with public key hash"))
    }
    compute_t1_hat(priv.t1[..<k], t1)
    return (priv, nil)
}

export function testing_only_private_key_semi_expanded_bytes(priv: &PrivateKey) -> [byte] {
    let k = priv.pub.p.k
    let l = priv.pub.p.l
    let η = priv.pub.p.η
    let mutable sk = ([byte])::with_capacity(semi_expanded_priv_key_size(priv.pub.p))
    sk = sk.extend(priv.pub.raw[..<32])
    sk = sk.extend(priv.k[..])
    sk = sk.extend(priv.pub.tr[..])
    for i in 0..<l {
        sk = bit_pack_slow(sk, inverse_ntt(priv.s1[i]), η, η)
    }
    for i in 0..<k {
        sk = bit_pack_slow(sk, inverse_ntt(priv.s2[i]), η, η)
    }
    const BOUND = 1 << (13 - 1)
    for i in 0..<k {
        sk = bit_pack_slow(sk, inverse_ntt(priv.t0[i]), BOUND - 1, BOUND)
    }
    return sk
}

function sk_decode(mutable sk: [byte], p: Parameters) -> ([byte; 32], [byte; 32], [byte; 64], [RingElement], [RingElement], [RingElement], Error) {
    let ρ: [byte; 32] = ([byte; 32])::zero()
    let k_1: [byte; 32] = ([byte; 32])::zero()
    let tr: [byte; 64] = ([byte; 64])::zero()
    let mutable s1: [RingElement] = nil
    let mutable s2: [RingElement] = nil
    let mutable t0: [RingElement] = nil
    let mutable err: Error = nil
    let k = p.k
    let l = p.l
    let η = p.η
    if sk.length() != semi_expanded_priv_key_size(p) {
        err = errors::new("mldsa: invalid semi-expanded private key size")
        return (ρ, k_1, tr, s1, s2, t0, err)
    }
    ρ[..].copy_from(sk[..<32])
    sk = sk[32..]
    k_1[..].copy_from(sk[..<32])
    sk = sk[32..]
    tr[..].copy_from(sk[..<64])
    sk = sk[64..]
    s1 = ([RingElement])::with_length(l)
    for i in 0..<l {
        let length = N * bits::len((η as uint) * 2) / 8
        (s1[i], err) = bit_unpack_slow(sk[..<length], η, η)
        if err != nil {
            return (ρ, k_1, tr, s1, s2, t0, err)
        }
        sk = sk[length..]
    }
    s2 = ([RingElement])::with_length(k)
    for i in 0..<k {
        let length = N * bits::len((η as uint) * 2) / 8
        (s2[i], err) = bit_unpack_slow(sk[..<length], η, η)
        if err != nil {
            return (ρ, k_1, tr, s1, s2, t0, err)
        }
        sk = sk[length..]
    }
    const BOUND = 1 << (13 - 1)
    t0 = ([RingElement])::with_length(k)
    for i in 0..<k {
        let length = N * 13 / 8
        (t0[i], err) = bit_unpack_slow(sk[..<length], BOUND - 1, BOUND)
        if err != nil {
            return (ρ, k_1, tr, s1, s2, t0, err)
        }
        sk = sk[length..]
    }
    return (ρ, k_1, tr, s1, s2, t0, err)
}

function bit_pack_slow(buf: [byte], r: RingElement, a: integer, b: integer) -> [byte] {
    let bitlen = bits::len((a + b) as uint)
    if bitlen <= 0 or bitlen > 16 {
        panic("mldsa: internal error: invalid bitlen")
    }
    let (out, mutable v) = slice_for_append(buf, N * bitlen / 8)
    let mutable acc: uint32 = 0
    let mutable acc_bits: uint = 0
    for i in 0..<r.length() {
        let w = (b as int32) - field_centered_mod(r[i])
        acc |= (w as uint32) << acc_bits
        acc_bits += bitlen as uint
        while acc_bits >= 8 {
            v[0] = acc as byte
            v = v[1..]
            acc >>= 8
            acc_bits -= 8
        }
    }
    if acc_bits > 0 {
        v[0] = acc as byte
    }
    return out
}

function bit_unpack_slow(v: [byte], a: integer, b: integer) -> (RingElement, Error) {
    let bitlen = bits::len((a + b) as uint)
    if bitlen <= 0 or bitlen > 16 {
        panic("mldsa: internal error: invalid bitlen")
    }
    if v.length() != N * bitlen / 8 {
        return (RingElement::zero(), errors::new("mldsa: invalid input length for bitUnpackSlow"))
    }
    let mask = ((1 << bitlen) - 1) as uint32
    let max_value = (a + b) as uint32
    let mutable r: RingElement = RingElement::zero()
    let mutable acc: uint32 = 0
    let mutable acc_bits: uint = 0
    let mutable v_idx = 0
    for i in 0..<r.length() {
        while acc_bits < bitlen as uint {
            if v_idx < v.length() {
                acc |= (v[v_idx] as uint32) << acc_bits
                v_idx += 1
                acc_bits += 8
            }
        }
        let w = acc & mask
        if w > max_value {
            return (RingElement::zero(), errors::new("mldsa: coefficient out of range"))
        }
        r[i] = field_sub_to_montgomery(b as uint32, w)
        acc >>= bitlen
        acc_bits -= bitlen as uint
    }
    return (r, nil)
}
