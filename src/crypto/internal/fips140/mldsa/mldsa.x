// Copyright 2025 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.2 — src/crypto/internal/fips140/mldsa/mldsa.x
module mldsa

import bytes
import crypto.internal.fips140
import crypto.internal.fips140.drbg
import crypto.internal.fips140.sha3
import crypto.internal.fips140.subtle
import crypto.internal.fips140deps.byteorder
import errors

struct Parameters {
    k: integer,
    l: integer,
    η: integer,
    γ1: integer,
    γ2: integer,
    λ: integer,
    τ: integer,
    ω: integer,
}

let params44 = Parameters { k: 4, l: 4, η: 2, γ1: 17, γ2: 88, λ: 128, τ: 39, ω: 80 }

let params65 = Parameters { k: 6, l: 5, η: 4, γ1: 19, γ2: 32, λ: 192, τ: 49, ω: 55 }

let params87 = Parameters { k: 8, l: 7, η: 2, γ1: 19, γ2: 32, λ: 256, τ: 60, ω: 75 }

function pub_key_size(p: Parameters) -> integer {
    return 32 + p.k * N * 10 / 8
}

function sig_size(p: Parameters) -> integer {
    return p.λ / 4 + p.l * N * (p.γ1 + 1) / 8 + p.ω + p.k
}

export const PRIVATE_KEY_SIZE = 32

export const PUBLIC_KEY_SIZE44 = 32 + 4 * N * 10 / 8

export const PUBLIC_KEY_SIZE65 = 32 + 6 * N * 10 / 8

export const PUBLIC_KEY_SIZE87 = 32 + 8 * N * 10 / 8

export const SIGNATURE_SIZE44 = 128 / 4 + 4 * N * (17 + 1) / 8 + 80 + 4

export const SIGNATURE_SIZE65 = 192 / 4 + 5 * N * (19 + 1) / 8 + 55 + 6

export const SIGNATURE_SIZE87 = 256 / 4 + 7 * N * (19 + 1) / 8 + 75 + 8

const MAX_K = 8

const MAX_L = 7

const MAXΛ = 256

const MAXΓ1 = 19

const MAX_PUB_KEY_SIZE = PUBLIC_KEY_SIZE87

export struct PrivateKey {
    seed: [byte; 32],
    pub: PublicKey,
    a: [NttElement; MAX_K * MAX_L],
    t1: [NttElement; MAX_K],
    s1: [NttElement; MAX_L],
    s2: [NttElement; MAX_K],
    t0: [NttElement; MAX_K],
    k: [byte; 32],
}

export function (priv: &PrivateKey).equal(x: &PrivateKey) -> boolean {
    return priv.pub.p == x.pub.p and subtle::constant_time_compare(priv.seed[..], x.seed[..]) == 1
}

export function (priv: &PrivateKey).bytes() -> [byte] {
    let seed = priv.seed
    return seed[..]
}

export function (mutable priv: &PrivateKey).public_key() -> &PublicKey {
    return &priv.pub
}

export struct PublicKey {
    raw: [byte; MAX_PUB_KEY_SIZE],
    p: Parameters,
    tr: [byte; 64],
}

export function (pub: &PublicKey).equal(x: &PublicKey) -> boolean {
    let size = pub_key_size(pub.p)
    return pub.p == x.p and subtle::constant_time_compare(pub.raw[..<size], x.raw[..<size]) == 1
}

export function (pub: &PublicKey).bytes() -> [byte] {
    let size = pub_key_size(pub.p)
    return bytes::clone(pub.raw[..<size])
}

export function (pub: &PublicKey).parameters() -> string {
    when pub.p is {
        params44 => {
            return "ML-DSA-44"
        }
        params65 => {
            return "ML-DSA-65"
        }
        params87 => {
            return "ML-DSA-87"
        }
        _ => {
            panic("mldsa: internal error: unknown parameters")
        }
    }
}

export function generate_key44() -> &PrivateKey {
    fips_self_test()
    fips140::record_approved()
    let mutable seed: [byte; 32] = ([byte; 32])::zero()
    drbg::read(seed[..])
    let priv = new_private_key(&seed, params44)
    fips_pct(priv)
    return priv
}

export function generate_key65() -> &PrivateKey {
    fips_self_test()
    fips140::record_approved()
    let mutable seed: [byte; 32] = ([byte; 32])::zero()
    drbg::read(seed[..])
    let priv = new_private_key(&seed, params65)
    fips_pct(priv)
    return priv
}

export function generate_key87() -> &PrivateKey {
    fips_self_test()
    fips140::record_approved()
    let mutable seed: [byte; 32] = ([byte; 32])::zero()
    drbg::read(seed[..])
    let priv = new_private_key(&seed, params87)
    fips_pct(priv)
    return priv
}

let err_invalid_seed_length = errors::new("mldsa: invalid seed length")

export function new_private_key44(seed: [byte]) -> (&PrivateKey, Error) {
    fips_self_test()
    fips140::record_approved()
    if seed.length() != 32 {
        return (nil, err_invalid_seed_length)
    }
    return (new_private_key(seed as &[byte; 32], params44), nil)
}

export function new_private_key65(seed: [byte]) -> (&PrivateKey, Error) {
    fips_self_test()
    fips140::record_approved()
    if seed.length() != 32 {
        return (nil, err_invalid_seed_length)
    }
    return (new_private_key(seed as &[byte; 32], params65), nil)
}

export function new_private_key87(seed: [byte]) -> (&PrivateKey, Error) {
    fips_self_test()
    fips140::record_approved()
    if seed.length() != 32 {
        return (nil, err_invalid_seed_length)
    }
    return (new_private_key(seed as &[byte; 32], params87), nil)
}

function new_private_key(seed: &[byte; 32], p: Parameters) -> &PrivateKey {
    let k = p.k
    let l = p.l
    let mutable priv = &PrivateKey { pub: PublicKey { p: p } }
    priv.seed = *seed
    let mutable ξ = sha3::new_shake256()
    ξ.write(seed[..])
    ξ.write([k as byte, l as byte])
    let ρ = ([byte])::with_length(32)
    let ρs = ([byte])::with_length(64)
    ξ.read(ρ)
    ξ.read(ρs)
    ξ.read(priv.k[..])
    let a = priv.a[..<k * l]
    compute_matrix_a(a, ρ, p)
    let mutable s1 = priv.s1[..<l]
    for r in 0..<l {
        s1[r] = ntt(sample_bounded_poly(ρs, r as byte, p))
    }
    let mutable s2 = priv.s2[..<k]
    for r in 0..<k {
        s2[r] = ntt(sample_bounded_poly(ρs, (l + r) as byte, p))
    }
    let mutable t_hat = ([NttElement])::with_length_and_capacity(k, MAX_K)
    for i in 0..<t_hat.length() {
        t_hat[i] = s2[i]
        for j in 0..<s1.length() {
            t_hat[i] = poly_add(t_hat[i], ntt_mul(a[i * l + j], s1[j]))
        }
    }
    let mutable t = ([RingElement])::with_length_and_capacity(k, MAX_K)
    for i in 0..<t_hat.length() {
        t[i] = inverse_ntt(t_hat[i])
    }
    let mutable t1 = ([[uint16; N]])::with_length_and_capacity(k, MAX_K)
    let mutable t0 = priv.t0[..<k]
    for i in 0..<t.length() {
        let mutable w: RingElement = RingElement::zero()
        for j in 0..<t[i].length() {
            (t1[i][j], w[j]) = power2_round(t[i][j])
        }
        t0[i] = ntt(w)
    }
    let pk = pk_encode(priv.pub.raw[..<0], ρ, t1, p)
    priv.pub.tr = compute_public_key_hash(pk)
    compute_t1_hat(priv.t1[..<k], t1)
    return priv
}

function compute_matrix_a(mutable a: [NttElement], ρ: [byte], p: Parameters) {
    let k = p.k
    let l = p.l
    for r in 0..<k {
        for s in 0..<l {
            a[r * l + s] = sample_ntt(ρ, s as byte, r as byte)
        }
    }
}

function compute_public_key_hash(pk: [byte]) -> [byte; 64] {
    let mutable h = sha3::new_shake256()
    h.write(pk)
    let tr: [byte; 64] = ([byte; 64])::zero()
    h.read(tr[..])
    return tr
}

function compute_t1_hat(mutable t1_hat: [NttElement], t1: [[uint16; N]]) {
    for i in 0..<t1.length() {
        let mutable w: RingElement = RingElement::zero()
        for j in 0..<t1[i].length() {
            let (z, _) = field_to_montgomery((t1[i][j] as uint32) << 13)
            w[j] = z
        }
        t1_hat[i] = ntt(w)
    }
}

function pk_encode(buf: [byte], ρ: [byte], t1: [[uint16; N]], p: Parameters) -> [byte] {
    let mutable pk = buf.extend(ρ)
    for w in t1[..<p.k] {
        {
            let mutable i = 0
            while i < N {
                let c0 = w[i]
                let c1 = w[i + 1]
                let c2 = w[i + 2]
                let c3 = w[i + 3]
                let b0 = (c0 >> 0) as byte
                let b1 = ((c0 >> 8) | (c1 << 2)) as byte
                let b2 = ((c1 >> 6) | (c2 << 4)) as byte
                let b3 = ((c2 >> 4) | (c3 << 6)) as byte
                let b4 = (c3 >> 2) as byte
                pk = pk.appending_all([b0, b1, b2, b3, b4])
                i += 4
            }
        }
    }
    return pk
}

function pk_decode(mutable pk: [byte], mutable t1: [[uint16; N]], p: Parameters) -> ([byte], Error) {
    let mutable ρ: [byte] = nil
    if pk.length() != pub_key_size(p) {
        return (nil, err_invalid_public_key_length)
    }
    (ρ, pk) = (pk[..<32], pk[32..])
    for r in 0..<t1.length() {
        {
            let mutable i = 0
            while i < N {
                let b0 = pk[0]
                let b1 = pk[1]
                let b2 = pk[2]
                let b3 = pk[3]
                let b4 = pk[4]
                t1[r][i + 0] = ((b0 >> 0) as uint16) | (((b1 & 0b0000_0011) as uint16) << 8)
                t1[r][i + 1] = ((b1 >> 2) as uint16) | (((b2 & 0b0000_1111) as uint16) << 6)
                t1[r][i + 2] = ((b2 >> 4) as uint16) | (((b3 & 0b0011_1111) as uint16) << 4)
                t1[r][i + 3] = ((b3 >> 6) as uint16) | (((b4 & 0b1111_1111) as uint16) << 2)
                pk = pk[5..]
                i += 4
            }
        }
    }
    return (ρ, nil)
}

let err_invalid_public_key_length = errors::new("mldsa: invalid public key length")

export function new_public_key44(pk: [byte]) -> (&PublicKey, Error) {
    return new_public_key(&PublicKey {}, pk, params44)
}

export function new_public_key65(pk: [byte]) -> (&PublicKey, Error) {
    return new_public_key(&PublicKey {}, pk, params65)
}

export function new_public_key87(pk: [byte]) -> (&PublicKey, Error) {
    return new_public_key(&PublicKey {}, pk, params87)
}

function new_public_key(mutable pub: &PublicKey, pk: [byte], p: Parameters) -> (&PublicKey, Error) {
    if pk.length() != pub_key_size(p) {
        return (nil, err_invalid_public_key_length)
    }
    pub.p = p
    pub.raw[..].copy_from(pk)
    pub.tr = compute_public_key_hash(pk)
    return (pub, nil)
}

let err_context_too_long = errors::new("mldsa: context too long")

let err_message_hash_length = errors::new("mldsa: invalid message hash length")

let err_random_length = errors::new("mldsa: invalid random length")

export function sign(priv: &PrivateKey, msg: [byte], context: string) -> ([byte], Error) {
    fips_self_test()
    fips140::record_approved()
    let mutable random: [byte; 32] = ([byte; 32])::zero()
    drbg::read(random[..])
    let (mutable μ, err) = compute_message_hash(priv.pub.tr[..], msg, context)
    if err != nil {
        return (nil, err)
    }
    return (sign_internal(priv, &μ, &random), nil)
}

export function sign_deterministic(priv: &PrivateKey, msg: [byte], context: string) -> ([byte], Error) {
    fips_self_test()
    fips140::record_approved()
    let mutable random: [byte; 32] = ([byte; 32])::zero()
    let (mutable μ, err) = compute_message_hash(priv.pub.tr[..], msg, context)
    if err != nil {
        return (nil, err)
    }
    return (sign_internal(priv, &μ, &random), nil)
}

export function testing_only_sign_with_random(priv: &PrivateKey, msg: [byte], context: string, random: [byte]) -> ([byte], Error) {
    fips_self_test()
    fips140::record_approved()
    let (mutable μ, err) = compute_message_hash(priv.pub.tr[..], msg, context)
    if err != nil {
        return (nil, err)
    }
    if random.length() != 32 {
        return (nil, err_random_length)
    }
    return (sign_internal(priv, &μ, random as &[byte; 32]), nil)
}

export function sign_external_mu(priv: &PrivateKey, μ: [byte]) -> ([byte], Error) {
    fips_self_test()
    fips140::record_approved()
    let mutable random: [byte; 32] = ([byte; 32])::zero()
    drbg::read(random[..])
    if μ.length() != 64 {
        return (nil, err_message_hash_length)
    }
    return (sign_internal(priv, μ as &[byte; 64], &random), nil)
}

export function sign_external_mu_deterministic(priv: &PrivateKey, μ: [byte]) -> ([byte], Error) {
    fips_self_test()
    fips140::record_approved()
    let mutable random: [byte; 32] = ([byte; 32])::zero()
    if μ.length() != 64 {
        return (nil, err_message_hash_length)
    }
    return (sign_internal(priv, μ as &[byte; 64], &random), nil)
}

export function testing_only_sign_external_mu_with_random(priv: &PrivateKey, μ: [byte], random: [byte]) -> ([byte], Error) {
    fips_self_test()
    fips140::record_approved()
    if μ.length() != 64 {
        return (nil, err_message_hash_length)
    }
    if random.length() != 32 {
        return (nil, err_random_length)
    }
    return (sign_internal(priv, μ as &[byte; 64], random as &[byte; 32]), nil)
}

function compute_message_hash(tr: [byte], msg: [byte], context: string) -> ([byte; 64], Error) {
    if context.length() > 255 {
        return (([byte; 64])::zero(), err_context_too_long)
    }
    let mutable h = sha3::new_shake256()
    h.write(tr)
    h.write([0])
    h.write([context.length() as byte])
    h.write(context as [byte])
    h.write(msg)
    let μ: [byte; 64] = ([byte; 64])::zero()
    h.read(μ[..])
    return (μ, nil)
}

function sign_internal(priv: &PrivateKey, μ: &[byte; 64], random: &[byte; 32]) -> [byte] {
    let _mdef_0_0 = priv.pub.p
    let _mdef_0_1 = priv.pub.p.k
    let _mdef_0_2 = priv.pub.p.l
    let p = _mdef_0_0
    let k = _mdef_0_1
    let l = _mdef_0_2
    let a = priv.a[..<k * l]
    let s1 = priv.s1[..<l]
    let s2 = priv.s2[..<k]
    let t0 = priv.t0[..<k]
    let β = p.τ * p.η
    let γ1 = (1 << p.γ1) as uint32
    let γ1β = γ1 - (β as uint32)
    let γ2 = (Q - 1) / (p.γ2 as uint32)
    let γ2β = γ2 - (β as uint32)
    let mutable h_1 = sha3::new_shake256()
    h_1.write(priv.k[..])
    h_1.write(random[..])
    h_1.write(μ[..])
    let nonce = ([byte])::with_length(64)
    h_1.read(nonce)
    let mutable κ = 0
    label 'sign:
    loop {
        let mutable y = ([RingElement])::with_length_and_capacity(l, MAX_L)
        for r in 0..<y.length() {
            let counter = ([byte])::with_length(2)
            byteorder::le_put_uint16(counter, κ as uint16)
            κ += 1
            h_1.reset()
            h_1.write(nonce)
            h_1.write(counter)
            let v = ([byte])::with_length_and_capacity((p.γ1 + 1) * N / 8, (MAXΓ1 + 1) * N / 8)
            h_1.read(v)
            y[r] = bit_unpack(v, p)
        }
        let mutable y_hat = ([NttElement])::with_length_and_capacity(l, MAX_L)
        for i in 0..<y.length() {
            y_hat[i] = ntt(y[i])
        }
        let mutable w = ([RingElement])::with_length_and_capacity(k, MAX_K)
        for i in 0..<w.length() {
            let mutable w_hat: NttElement = NttElement::zero()
            for j in 0..<l {
                w_hat = poly_add(w_hat, ntt_mul(a[i * l + j], y_hat[j]))
            }
            w[i] = inverse_ntt(w_hat)
        }
        h_1.reset()
        h_1.write(μ[..])
        for i in 0..<w.length() {
            w1_encode(h_1, high_bits(w[i], p), p)
        }
        let ch = ([byte])::with_length_and_capacity(p.λ / 4, MAXΛ / 4)
        h_1.read(ch)
        let c = ntt(sample_in_ball(ch, p))
        let mutable cs1 = ([RingElement])::with_length_and_capacity(l, MAX_L)
        for i in 0..<cs1.length() {
            cs1[i] = inverse_ntt(ntt_mul(c, s1[i]))
        }
        let mutable cs2 = ([RingElement])::with_length_and_capacity(k, MAX_K)
        for i in 0..<cs2.length() {
            cs2[i] = inverse_ntt(ntt_mul(c, s2[i]))
        }
        let mutable z = ([RingElement])::with_length_and_capacity(l, MAX_L)
        for i in 0..<y.length() {
            z[i] = poly_add(y[i], cs1[i])
            if coefficients_exceed_bound(z[i], γ1β) {
                if testing_only_rejection_reason != nil {
                    testing_only_rejection_reason("z")
                }
                continue 'sign
            }
        }
        for i in 0..<w.length() {
            let r0 = poly_sub(w[i], cs2[i])
            if low_bits_exceed_bound(r0, γ2β, p) {
                if testing_only_rejection_reason != nil {
                    testing_only_rejection_reason("r0")
                }
                continue 'sign
            }
        }
        let mutable ct0 = ([RingElement])::with_length_and_capacity(k, MAX_K)
        for i in 0..<ct0.length() {
            ct0[i] = inverse_ntt(ntt_mul(c, t0[i]))
            if coefficients_exceed_bound(ct0[i], γ2) {
                if testing_only_rejection_reason != nil {
                    testing_only_rejection_reason("ct0")
                }
                continue 'sign
            }
        }
        let mutable count1s = 0
        let mutable h = ([[byte; N]])::with_length_and_capacity(k, MAX_K)
        for i in 0..<w.length() {
            let mutable count: integer = 0
            (h[i], count) = make_hint(ct0[i], w[i], cs2[i], p)
            count1s += count
        }
        if count1s > p.ω {
            if testing_only_rejection_reason != nil {
                testing_only_rejection_reason("h")
            }
            continue 'sign
        }
        return sig_encode(ch, z, h, p)
    }
}

// testing_only_rejection_reason is set in tests, to ensure that all rejection
// paths are covered. If not nil, it is called with a string describing the
// reason for rejection: "z", "r0", "ct0", or "h".
let mutable testing_only_rejection_reason: (string) -> unit

// w1_encode implements w1Encode from FIPS 204, writing directly into H.
function w1_encode(mutable h: &sha3::SHAKE, w: [byte; N], p: Parameters) {
    when p.γ2 is {
        32 => {
            let mutable buf = ([byte])::with_length(4 * N / 8)
            {
                let mutable i = 0
                while i < N {
                    let b0 = w[i]
                    let b1 = w[i + 1]
                    buf[i / 2] = b0 | (b1 << 4)
                    i += 2
                }
            }
            h.write(buf)
        }
        88 => {
            let mutable buf = ([byte])::with_length(6 * N / 8)
            {
                let mutable i = 0
                while i < N {
                    let b0 = w[i]
                    let b1 = w[i + 1]
                    let b2 = w[i + 2]
                    let b3 = w[i + 3]
                    buf[3 * i / 4 + 0] = (b0 >> 0) | (b1 << 6)
                    buf[3 * i / 4 + 1] = (b1 >> 2) | (b2 << 4)
                    buf[3 * i / 4 + 2] = (b2 >> 4) | (b3 << 2)
                    i += 4
                }
            }
            h.write(buf)
        }
        _ => {
            panic("mldsa: internal error: unsupported γ2")
        }
    }
}

function coefficients_exceed_bound(w: RingElement, bound: uint32) -> boolean {
    for i in 0..<w.length() {
        if field_infinity_norm(w[i]) >= bound {
            return true
        }
    }
    return false
}

function low_bits_exceed_bound(w: RingElement, bound: uint32, p: Parameters) -> boolean {
    when p.γ2 is {
        32 => {
            for i in 0..<w.length() {
                let (_, r0) = decompose32(w[i])
                if constant_time_abs(r0) >= bound {
                    return true
                }
            }
        }
        88 => {
            for i in 0..<w.length() {
                let (_, r0) = decompose88(w[i])
                if constant_time_abs(r0) >= bound {
                    return true
                }
            }
        }
        _ => {
            panic("mldsa: internal error: unsupported γ2")
        }
    }
    return false
}

let err_invalid_signature_length = errors::new("mldsa: invalid signature length")

let err_invalid_signature_coeff_bounds = errors::new("mldsa: invalid signature")

let err_invalid_signature_challenge = errors::new("mldsa: invalid signature")

let err_invalid_signature_hint_limits = errors::new("mldsa: invalid signature encoding")

let err_invalid_signature_hint_index_order = errors::new("mldsa: invalid signature encoding")

let err_invalid_signature_hint_extra_indices = errors::new("mldsa: invalid signature encoding")

export function verify(pub: &PublicKey, msg: [byte], sig: [byte], context: string) -> Error {
    fips_self_test()
    fips140::record_approved()
    let (mutable μ, err) = compute_message_hash(pub.tr[..], msg, context)
    if err != nil {
        return err
    }
    return verify_internal(pub, &μ, sig)
}

export function verify_external_mu(pub: &PublicKey, μ: [byte], sig: [byte]) -> Error {
    fips_self_test()
    fips140::record_approved()
    if μ.length() != 64 {
        return err_message_hash_length
    }
    return verify_internal(pub, μ as &[byte; 64], sig)
}

function verify_internal(pub: &PublicKey, μ: &[byte; 64], sig: [byte]) -> Error {
    let _mdef_1_0 = pub.p
    let _mdef_1_1 = pub.p.k
    let _mdef_1_2 = pub.p.l
    let p = _mdef_1_0
    let k = _mdef_1_1
    let l = _mdef_1_2
    let β = p.τ * p.η
    let γ1 = (1 << p.γ1) as uint32
    let γ1β = γ1 - (β as uint32)
    let t1 = ([[uint16; N]])::with_length_and_capacity(k, MAX_K)
    let (ρ, mutable err) = pk_decode(pub.raw[..<pub_key_size(pub.p)], t1, p)
    if err != nil {
        return err
    }
    let a = ([NttElement])::with_length_and_capacity(k * l, MAX_K * MAX_L)
    compute_matrix_a(a, ρ, p)
    let t1_hat = ([NttElement])::with_length_and_capacity(k, MAX_K)
    compute_t1_hat(t1_hat, t1)
    let z = ([RingElement])::with_length_and_capacity(l, MAX_L)
    let h = ([[byte; N]])::with_length_and_capacity(k, MAX_K)
    let (ch, _re_2_1) = sig_decode(sig, z, h, p)
    err = _re_2_1
    if err != nil {
        return err
    }
    let c = ntt(sample_in_ball(ch, p))
    let mutable z_hat = ([NttElement])::with_length_and_capacity(l, MAX_L)
    for i in 0..<z_hat.length() {
        z_hat[i] = ntt(z[i])
    }
    let mutable w = ([RingElement])::with_length_and_capacity(k, MAX_K)
    for i in 0..<w.length() {
        let mutable w_hat: NttElement = NttElement::zero()
        for j in 0..<l {
            w_hat = poly_add(w_hat, ntt_mul(a[i * l + j], z_hat[j]))
        }
        w_hat = poly_sub(w_hat, ntt_mul(c, t1_hat[i]))
        w[i] = inverse_ntt(w_hat)
    }
    let mutable w1 = ([[byte; N]])::with_length_and_capacity(k, MAX_K)
    for i in 0..<w.length() {
        w1[i] = use_hint(w[i], h[i], p)
    }
    let mutable h_1 = sha3::new_shake256()
    h_1.write(μ[..])
    for i in 0..<w.length() {
        w1_encode(h_1, w1[i], p)
    }
    let computed_ch = ([byte])::with_length_and_capacity(p.λ / 4, MAXΛ / 4)
    h_1.read(computed_ch)
    for i in 0..<z.length() {
        if coefficients_exceed_bound(z[i], γ1β) {
            return err_invalid_signature_coeff_bounds
        }
    }
    if not bytes::equal(ch, computed_ch) {
        return err_invalid_signature_challenge
    }
    return nil
}

function sig_encode(ch: [byte], z: [RingElement], h: [[byte; N]], p: Parameters) -> [byte] {
    let mutable sig = ([byte])::with_capacity(sig_size(p))
    sig = sig.extend(ch)
    for i in 0..<z.length() {
        sig = bit_pack(sig, z[i], p)
    }
    sig = hint_encode(sig, h, p)
    return sig
}

function sig_decode(mutable sig: [byte], mutable z: [RingElement], h: [[byte; N]], p: Parameters) -> ([byte], Error) {
    let mutable ch: [byte] = nil
    if sig.length() != sig_size(p) {
        return (nil, err_invalid_signature_length)
    }
    (ch, sig) = (sig[..<p.λ / 4], sig[p.λ / 4..])
    for i in 0..<z.length() {
        let length = (p.γ1 + 1) * N / 8
        z[i] = bit_unpack(sig[..<length], p)
        sig = sig[length..]
    }
    {
        let err = hint_decode(sig, h, p)
        if err != nil {
            return (nil, err)
        }
    }
    return (ch, nil)
}

function hint_encode(buf: [byte], h: [[byte; N]], p: Parameters) -> [byte] {
    let ω = p.ω
    let k = p.k
    let (out, mutable y) = slice_for_append(buf, ω + k)
    let mutable idx: byte = 0
    for i in 0..<k {
        for j in 0..<N {
            if h[i][j] != 0 {
                y[idx] = j as byte
                idx += 1
            }
        }
        y[ω + i] = idx
    }
    return out
}

function hint_decode(y: [byte], mutable h: [[byte; N]], p: Parameters) -> Error {
    let ω = p.ω
    let k = p.k
    if y.length() != ω + k {
        return errors::new("mldsa: internal error: invalid signature hint length")
    }
    let mutable idx: byte = 0
    for i in 0..<k {
        let limit = y[ω + i]
        if limit < idx or limit > ω as byte {
            return err_invalid_signature_hint_limits
        }
        let first = idx
        while idx < limit {
            if idx > first and y[idx - 1] >= y[idx] {
                return err_invalid_signature_hint_index_order
            }
            h[i][y[idx]] = 1
            idx += 1
        }
    }
    {
        let mutable i = idx
        while i < ω as byte {
            if y[i] != 0 {
                return err_invalid_signature_hint_extra_indices
            }
            i += 1
        }
    }
    return nil
}
