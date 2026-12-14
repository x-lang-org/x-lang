// Copyright 2025 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/crypto/hpke/pq.go
module hpke

import bytes
import crypto
import crypto.ecdh
import crypto.fips140
import crypto.internal.fips140.drbg
import crypto.internal.rand
import crypto.mlkem
import crypto.sha3
import errors
import internal.byteorder

let mlkem768_x25519_inner = &HybridKEM {
    id_field: 0x647a,
    label: "\\./" + "/^\\",
    curve: ecdh::x25519(),
    curve_seed_size: 32,
    curve_point_size: 32,
    pq_encaps_key_size: mlkem::ENCAPSULATION_KEY_SIZE768,
    pq_ciphertext_size: mlkem::CIPHERTEXT_SIZE768,
    pq_new_public_key: function(data: [byte]) -> (crypto::Encapsulator, Error) {
        return mlkem::new_encapsulation_key768(data)
    },
    pq_new_private_key: function(data: [byte]) -> (crypto::Decapsulator, Error) {
        return mlkem::new_decapsulation_key768(data)
    },
}

// mlkem768_x25519 returns a KEM implementing MLKEM768-X25519 (a.k.a. X-Wing)
// from draft-ietf-hpke-pq.
export function mlkem768_x25519() -> KEM {
    return mlkem768_x25519_inner
}

let mlkem768_p256_inner = &HybridKEM {
    id_field: 0x0050,
    label: "MLKEM768-P256",
    curve: ecdh::p256(),
    curve_seed_size: 32,
    curve_point_size: 65,
    pq_encaps_key_size: mlkem::ENCAPSULATION_KEY_SIZE768,
    pq_ciphertext_size: mlkem::CIPHERTEXT_SIZE768,
    pq_new_public_key: function(data: [byte]) -> (crypto::Encapsulator, Error) {
        return mlkem::new_encapsulation_key768(data)
    },
    pq_new_private_key: function(data: [byte]) -> (crypto::Decapsulator, Error) {
        return mlkem::new_decapsulation_key768(data)
    },
}

// mlkem768_p256 returns a KEM implementing MLKEM768-P256 from draft-ietf-hpke-pq.
export function mlkem768_p256() -> KEM {
    return mlkem768_p256_inner
}

let mlkem1024_p384_inner = &HybridKEM {
    id_field: 0x0051,
    label: "MLKEM1024-P384",
    curve: ecdh::p384(),
    curve_seed_size: 48,
    curve_point_size: 97,
    pq_encaps_key_size: mlkem::ENCAPSULATION_KEY_SIZE1024,
    pq_ciphertext_size: mlkem::CIPHERTEXT_SIZE1024,
    pq_new_public_key: function(data: [byte]) -> (crypto::Encapsulator, Error) {
        return mlkem::new_encapsulation_key1024(data)
    },
    pq_new_private_key: function(data: [byte]) -> (crypto::Decapsulator, Error) {
        return mlkem::new_decapsulation_key1024(data)
    },
}

// mlkem1024_p384 returns a KEM implementing MLKEM1024-P384 from draft-ietf-hpke-pq.
export function mlkem1024_p384() -> KEM {
    return mlkem1024_p384_inner
}

struct HybridKEM {
    id_field: uint16,
    label: string,
    curve: ecdh::Curve,
    curve_seed_size: integer,
    curve_point_size: integer,
    pq_encaps_key_size: integer,
    pq_ciphertext_size: integer,
    pq_new_public_key: ([byte]) -> (crypto::Encapsulator, Error),
    pq_new_private_key: ([byte]) -> (crypto::Decapsulator, Error),
}

export function (kem: &HybridKEM).id() -> uint16 {
    return kem.id_field
}

function (kem: &HybridKEM).enc_size() -> integer {
    return kem.pq_ciphertext_size + kem.curve_point_size
}

function (kem: &HybridKEM).shared_secret(ss_pq: [byte], ss_t: [byte], ct_t: [byte], ek_t: [byte]) -> [byte] {
    let mutable h = sha3::new256()
    h.write(ss_pq)
    h.write(ss_t)
    h.write(ct_t)
    h.write(ek_t)
    h.write(kem.label as [byte])
    return h.sum(nil)
}

struct HybridPublicKey {
    kem_field: &HybridKEM,
    t: &ecdh::PublicKey,
    pq: crypto::Encapsulator,
}

// new_hybrid_public_key returns a PublicKey implementing one of
// - MLKEM768-X25519 (a.k.a. X-Wing)
// - MLKEM768-P256
// - MLKEM1024-P384
// from draft-ietf-hpke-pq, depending on the underlying curve of t
// (`ecdh::x25519`, `ecdh::p256`, or `ecdh::p384`) and the type of pq (either
// *`mlkem::EncapsulationKey768` or *`mlkem::EncapsulationKey1024`).
// This function is meant for applications that already have instantiated
// crypto/ecdh and crypto/mlkem public keys. Otherwise, applications should use
// the `KEM.new_public_key` method of e.g. `mlkem768_x25519`.
export function new_hybrid_public_key(pq: crypto::Encapsulator, mutable t: &ecdh::PublicKey) -> (PublicKey, Error) {
    when t.curve() is {
        ecdh::x25519() => {
            {
                let (_, ok) = try_as<&mlkem::EncapsulationKey768>(pq)
                if not ok {
                    return (nil, errors::new("invalid PQ KEM for X25519 hybrid"))
                }
            }
            return (&HybridPublicKey { kem_field: mlkem768_x25519_inner, t: t, pq: pq }, nil)
        }
        ecdh::p256() => {
            {
                let (_, ok) = try_as<&mlkem::EncapsulationKey768>(pq)
                if not ok {
                    return (nil, errors::new("invalid PQ KEM for P-256 hybrid"))
                }
            }
            return (&HybridPublicKey { kem_field: mlkem768_p256_inner, t: t, pq: pq }, nil)
        }
        ecdh::p384() => {
            {
                let (_, ok) = try_as<&mlkem::EncapsulationKey1024>(pq)
                if not ok {
                    return (nil, errors::new("invalid PQ KEM for P-384 hybrid"))
                }
            }
            return (&HybridPublicKey { kem_field: mlkem1024_p384_inner, t: t, pq: pq }, nil)
        }
        _ => {
            return (nil, errors::new("unsupported curve"))
        }
    }
}

export function (kem: &HybridKEM).new_public_key(data: [byte]) -> (PublicKey, Error) {
    if data.length() != kem.pq_encaps_key_size + kem.curve_point_size {
        return (nil, errors::new("invalid public key size"))
    }
    let (pq, mutable err) = kem.pq_new_public_key(data[..<kem.pq_encaps_key_size])
    if err != nil {
        return (nil, err)
    }
    let mutable k: &ecdh::PublicKey = nil
    fips140::without_enforcement(function() {
        (k, err) = kem.curve.new_public_key(data[kem.pq_encaps_key_size..])
    })
    if err != nil {
        return (nil, err)
    }
    return new_hybrid_public_key(pq, k)
}

export function (pk: &HybridPublicKey).kem() -> KEM {
    return pk.kem_field
}

export function (mutable pk: &HybridPublicKey).bytes() -> [byte] {
    return pk.pq.bytes().extend(pk.t.bytes())
}

let mutable testing_only_encapsulate: () -> ([byte], [byte]) = nil

function (mutable pk: &HybridPublicKey).encap() -> ([byte], [byte], Error) {
    let mutable err: Error = nil
    let mutable sk_e: &ecdh::PrivateKey = nil
    fips140::without_enforcement(function() {
        (sk_e, err) = pk.t.curve().generate_key(rand::reader)
    })
    if err != nil {
        return (nil, nil, err)
    }
    if testing_only_generate_key != nil {
        sk_e = testing_only_generate_key()
    }
    let mutable ss_t: [byte] = nil
    fips140::without_enforcement(function() {
        (ss_t, err) = sk_e.ecdh(pk.t)
    })
    if err != nil {
        return (nil, nil, err)
    }
    let ct_t = sk_e.public_key().bytes()
    let (mutable ss_pq, mutable ct_pq) = pk.pq.encapsulate()
    if testing_only_encapsulate != nil {
        (ss_pq, ct_pq) = testing_only_encapsulate()
    }
    let ss = pk.kem_field.shared_secret(ss_pq, ss_t, ct_t, pk.t.bytes())
    let ct = ct_pq.extend(ct_t)
    return (ss, ct, nil)
}

struct HybridPrivateKey {
    kem_field: &HybridKEM,
    seed: [byte],
    t: ecdh::KeyExchanger,
    pq: crypto::Decapsulator,
}

// new_hybrid_private_key returns a PrivateKey implementing
// - MLKEM768-X25519 (a.k.a. X-Wing)
// - MLKEM768-P256
// - MLKEM1024-P384
// from draft-ietf-hpke-pq, depending on the underlying curve of t
// (`ecdh::x25519`, `ecdh::p256`, or `ecdh::p384`) and the type of pq.Encapsulator()
// (either *`mlkem::EncapsulationKey768` or *`mlkem::EncapsulationKey1024`).
// This function is meant for applications that already have instantiated
// crypto/ecdh and crypto/mlkem private keys, or another implementation of a
// `ecdh::KeyExchanger` and `crypto::Decapsulator` (e.g. a hardware key).
// Otherwise, applications should use the `KEM.new_private_key` method of e.g.
// `mlkem768_x25519`.
export function new_hybrid_private_key(pq: crypto::Decapsulator, t: ecdh::KeyExchanger) -> (PrivateKey, Error) {
    return new_hybrid_private_key_inner(pq, t, nil)
}

export function (mutable kem: &HybridKEM).generate_key() -> (PrivateKey, Error) {
    let seed = ([byte])::with_length(32)
    drbg::read(seed)
    return kem.new_private_key(seed)
}

export function (kem: &HybridKEM).new_private_key(priv: [byte]) -> (PrivateKey, Error) {
    if priv.length() != 32 {
        return (nil, errors::new("hpke: invalid hybrid KEM secret length"))
    }
    let mutable s = sha3::new_shake256()
    s.write(priv)
    let seed_pq = ([byte])::with_length(mlkem::SEED_SIZE)
    s.read(seed_pq)
    let (pq, mutable err) = kem.pq_new_private_key(seed_pq)
    if err != nil {
        return (nil, err)
    }
    let seed_t = ([byte])::with_length(kem.curve_seed_size)
    loop {
        s.read(seed_t)
        let mutable k: ecdh::KeyExchanger = nil
        fips140::without_enforcement(function() {
            (k, err) = kem.curve.new_private_key(seed_t)
        })
        if err != nil {
            continue
        }
        return new_hybrid_private_key_inner(pq, k, priv)
    }
}

function new_hybrid_private_key_inner(pq: crypto::Decapsulator, t: ecdh::KeyExchanger, seed: [byte]) -> (PrivateKey, Error) {
    when t.curve() is {
        ecdh::x25519() => {
            {
                let (_, ok) = try_as<&mlkem::EncapsulationKey768>(pq.encapsulator())
                if not ok {
                    return (nil, errors::new("invalid PQ KEM for X25519 hybrid"))
                }
            }
            return (&HybridPrivateKey { kem_field: mlkem768_x25519_inner, seed: bytes::clone(seed), t: t, pq: pq }, nil)
        }
        ecdh::p256() => {
            {
                let (_, ok) = try_as<&mlkem::EncapsulationKey768>(pq.encapsulator())
                if not ok {
                    return (nil, errors::new("invalid PQ KEM for P-256 hybrid"))
                }
            }
            return (&HybridPrivateKey { kem_field: mlkem768_p256_inner, seed: bytes::clone(seed), t: t, pq: pq }, nil)
        }
        ecdh::p384() => {
            {
                let (_, ok) = try_as<&mlkem::EncapsulationKey1024>(pq.encapsulator())
                if not ok {
                    return (nil, errors::new("invalid PQ KEM for P-384 hybrid"))
                }
            }
            return (&HybridPrivateKey { kem_field: mlkem1024_p384_inner, seed: bytes::clone(seed), t: t, pq: pq }, nil)
        }
        _ => {
            return (nil, errors::new("unsupported curve"))
        }
    }
}

export function (mutable kem: &HybridKEM).derive_key_pair(ikm: [byte]) -> (PrivateKey, Error) {
    let suite_id = byteorder::be_append_uint16("KEM" as [byte], kem.id_field)
    let (dk, err) = shake256().labeled_derive(suite_id, ikm, "DeriveKeyPair", nil, 32)
    if err != nil {
        return (nil, err)
    }
    return kem.new_private_key(dk)
}

export function (k: &HybridPrivateKey).kem() -> KEM {
    return k.kem_field
}

export function (k: &HybridPrivateKey).bytes() -> ([byte], Error) {
    if k.seed == nil {
        return (nil, errors::new("private key seed not available"))
    }
    return (k.seed, nil)
}

export function (k: &HybridPrivateKey).public_key() -> PublicKey {
    return &HybridPublicKey { kem_field: k.kem_field, t: k.t.public_key(), pq: k.pq.encapsulator() }
}

function (mutable k: &HybridPrivateKey).decap(enc: [byte]) -> ([byte], Error) {
    if enc.length() != k.kem_field.pq_ciphertext_size + k.kem_field.curve_point_size {
        return (nil, errors::new("invalid encapsulated key size"))
    }
    let ct_pq = enc[..<k.kem_field.pq_ciphertext_size]
    let ct_t = enc[k.kem_field.pq_ciphertext_size..]
    let (ss_pq, mutable err) = k.pq.decapsulate(ct_pq)
    if err != nil {
        return (nil, err)
    }
    let mutable pub: &ecdh::PublicKey = nil
    fips140::without_enforcement(function() {
        (pub, err) = k.t.curve().new_public_key(ct_t)
    })
    if err != nil {
        return (nil, err)
    }
    let mutable ss_t: [byte] = nil
    fips140::without_enforcement(function() {
        (ss_t, err) = k.t.ecdh(pub)
    })
    if err != nil {
        return (nil, err)
    }
    let ss = k.kem_field.shared_secret(ss_pq, ss_t, ct_t, k.t.public_key().bytes())
    return (ss, nil)
}

let mlkem768_inner = &MlkemKEM {
    id_field: 0x0041,
    ciphertext_size: mlkem::CIPHERTEXT_SIZE768,
    new_public_key_field: function(data: [byte]) -> (crypto::Encapsulator, Error) {
        return mlkem::new_encapsulation_key768(data)
    },
    new_private_key_field: function(data: [byte]) -> (crypto::Decapsulator, Error) {
        return mlkem::new_decapsulation_key768(data)
    },
    generate_key_field: function() -> (crypto::Decapsulator, Error) {
        return mlkem::generate_key768()
    },
}

// mlkem768 returns a KEM implementing ML-KEM-768 from draft-ietf-hpke-pq.
export function mlkem768() -> KEM {
    return mlkem768_inner
}

let mlkem1024_inner = &MlkemKEM {
    id_field: 0x0042,
    ciphertext_size: mlkem::CIPHERTEXT_SIZE1024,
    new_public_key_field: function(data: [byte]) -> (crypto::Encapsulator, Error) {
        return mlkem::new_encapsulation_key1024(data)
    },
    new_private_key_field: function(data: [byte]) -> (crypto::Decapsulator, Error) {
        return mlkem::new_decapsulation_key1024(data)
    },
    generate_key_field: function() -> (crypto::Decapsulator, Error) {
        return mlkem::generate_key1024()
    },
}

// mlkem1024 returns a KEM implementing ML-KEM-1024 from draft-ietf-hpke-pq.
export function mlkem1024() -> KEM {
    return mlkem1024_inner
}

struct MlkemKEM {
    id_field: uint16,
    ciphertext_size: integer,
    new_public_key_field: ([byte]) -> (crypto::Encapsulator, Error),
    new_private_key_field: ([byte]) -> (crypto::Decapsulator, Error),
    generate_key_field: () -> (crypto::Decapsulator, Error),
}

export function (kem: &MlkemKEM).id() -> uint16 {
    return kem.id_field
}

function (kem: &MlkemKEM).enc_size() -> integer {
    return kem.ciphertext_size
}

struct MlkemPublicKey {
    kem_field: &MlkemKEM,
    pq: crypto::Encapsulator,
}

// new_mlkem_public_key returns a KEMPublicKey implementing
// - ML-KEM-768
// - ML-KEM-1024
// from draft-ietf-hpke-pq, depending on the type of pub
// (*`mlkem::EncapsulationKey768` or *`mlkem::EncapsulationKey1024`).
// This function is meant for applications that already have an instantiated
// crypto/mlkem public key. Otherwise, applications should use the
// `KEM.new_public_key` method of e.g. `mlkem768`.
export function new_mlkem_public_key(pub: crypto::Encapsulator) -> (PublicKey, Error) {
    when pub is {
        &mlkem::EncapsulationKey768 => {
            return (&MlkemPublicKey { kem_field: mlkem768_inner, pq: pub }, nil)
        }
        &mlkem::EncapsulationKey1024 => {
            return (&MlkemPublicKey { kem_field: mlkem1024_inner, pq: pub }, nil)
        }
        _ => {
            return (nil, errors::new("unsupported public key type"))
        }
    }
}

export function (kem: &MlkemKEM).new_public_key(data: [byte]) -> (PublicKey, Error) {
    let (pq, err) = kem.new_public_key_field(data)
    if err != nil {
        return (nil, err)
    }
    return new_mlkem_public_key(pq)
}

export function (pk: &MlkemPublicKey).kem() -> KEM {
    return pk.kem_field
}

export function (pk: &MlkemPublicKey).bytes() -> [byte] {
    return pk.pq.bytes()
}

function (pk: &MlkemPublicKey).encap() -> ([byte], [byte], Error) {
    let (mutable ss, mutable ct) = pk.pq.encapsulate()
    if testing_only_encapsulate != nil {
        (ss, ct) = testing_only_encapsulate()
    }
    return (ss, ct, nil)
}

struct MlkemPrivateKey {
    kem_field: &MlkemKEM,
    pq: crypto::Decapsulator,
}

// new_mlkem_private_key returns a KEMPrivateKey implementing
// - ML-KEM-768
// - ML-KEM-1024
// from draft-ietf-hpke-pq, depending on the type of priv.Encapsulator()
// (either *`mlkem::EncapsulationKey768` or *`mlkem::EncapsulationKey1024`).
// This function is meant for applications that already have an instantiated
// crypto/mlkem private key. Otherwise, applications should use the
// `KEM.new_private_key` method of e.g. `mlkem768`.
export function new_mlkem_private_key(priv: crypto::Decapsulator) -> (PrivateKey, Error) {
    when priv.encapsulator() is {
        &mlkem::EncapsulationKey768 => {
            return (&MlkemPrivateKey { kem_field: mlkem768_inner, pq: priv }, nil)
        }
        &mlkem::EncapsulationKey1024 => {
            return (&MlkemPrivateKey { kem_field: mlkem1024_inner, pq: priv }, nil)
        }
        _ => {
            return (nil, errors::new("unsupported public key type"))
        }
    }
}

export function (kem: &MlkemKEM).generate_key() -> (PrivateKey, Error) {
    let (pq, err) = kem.generate_key_field()
    if err != nil {
        return (nil, err)
    }
    return new_mlkem_private_key(pq)
}

export function (kem: &MlkemKEM).new_private_key(priv: [byte]) -> (PrivateKey, Error) {
    let (pq, err) = kem.new_private_key_field(priv)
    if err != nil {
        return (nil, err)
    }
    return new_mlkem_private_key(pq)
}

export function (mutable kem: &MlkemKEM).derive_key_pair(ikm: [byte]) -> (PrivateKey, Error) {
    let suite_id = byteorder::be_append_uint16("KEM" as [byte], kem.id_field)
    let (dk, err) = shake256().labeled_derive(suite_id, ikm, "DeriveKeyPair", nil, 64)
    if err != nil {
        return (nil, err)
    }
    return kem.new_private_key(dk)
}

export function (k: &MlkemPrivateKey).kem() -> KEM {
    return k.kem_field
}

export function (k: &MlkemPrivateKey).bytes() -> ([byte], Error) {
    let (pq, ok) = try_as<interface { function bytes() -> [byte] }>(k.pq)
    if not ok {
        return (nil, errors::new("private key seed not available"))
    }
    return (pq.bytes(), nil)
}

export function (k: &MlkemPrivateKey).public_key() -> PublicKey {
    return &MlkemPublicKey { kem_field: k.kem_field, pq: k.pq.encapsulator() }
}

function (k: &MlkemPrivateKey).decap(enc: [byte]) -> ([byte], Error) {
    return k.pq.decapsulate(enc)
}
