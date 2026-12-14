// Copyright 2024 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// Package hpke implements Hybrid Public Key Encryption (HPKE) as defined in
// [RFC 9180].
//
// [RFC 9180]: https://www.rfc-editor.org/rfc/rfc9180.html

// Translated from go1.27.5 src/crypto/hpke/hpke.go
module hpke

import crypto.cipher
import errors
import internal.byteorder

struct Context {
    suite_id: [byte],
    export: (string, uint16) -> ([byte], Error),
    aead: cipher::AEAD,
    base_nonce: [byte],
    seq_num: uint64,
}

// Sender is a sending HPKE context. It is instantiated with a specific KEM
// encapsulation key (i.e. the public key), and it is stateful, incrementing the
// nonce counter for each `Sender.seal` call.
export struct Sender {
    context: &Context,
}

function (self_recv: Sender).next_nonce() -> [byte] {
    return self_recv.context.next_nonce()
}

// Recipient is a receiving HPKE context. It is instantiated with a specific KEM
// decapsulation key (i.e. the secret key), and it is stateful, incrementing the
// nonce counter for each successful `Recipient.open` call.
export struct Recipient {
    context: &Context,
}

function (self_recv: Recipient).next_nonce() -> [byte] {
    return self_recv.context.next_nonce()
}

function new_context(shared_secret: [byte], kem_id: uint16, kdf: KDF, aead: AEAD, info: [byte]) -> (&Context, Error) {
    let sid = suite_id(kem_id, kdf.id(), aead.id())
    if kdf.one_stage() {
        let mutable secrets = ([byte])::with_capacity(2 + 2 + shared_secret.length())
        secrets = byteorder::be_append_uint16(secrets, 0)
        secrets = byteorder::be_append_uint16(secrets, shared_secret.length() as uint16)
        secrets = secrets.extend(shared_secret)
        let mutable ks_context = ([byte])::with_capacity(1 + 2 + 2 + info.length())
        ks_context = ks_context.appending(0)
        ks_context = byteorder::be_append_uint16(ks_context, 0)
        ks_context = byteorder::be_append_uint16(ks_context, info.length() as uint16)
        ks_context = ks_context.extend(info)
        let (secret, mutable err) = kdf.labeled_derive(sid, secrets, "secret", ks_context, (aead.key_size() + aead.nonce_size() + kdf.size()) as uint16)
        if err != nil {
            return (nil, err)
        }
        let key = secret[..<aead.key_size()]
        let base_nonce = secret[aead.key_size()..<aead.key_size() + aead.nonce_size()]
        let exp_secret = secret[aead.key_size() + aead.nonce_size()..]
        let mutable a: cipher::AEAD = nil
        (a, err) = aead.aead(key)
        if err != nil {
            return (nil, err)
        }
        let export_item = function(exporter_context: string, length: uint16) -> ([byte], Error) {
            return kdf.labeled_derive(sid, exp_secret, "sec", exporter_context as [byte], length)
        }
        return (&Context { aead: a, suite_id: sid, export: export_item, base_nonce: base_nonce }, nil)
    }
    let (psk_id_hash, mutable err) = kdf.labeled_extract(sid, nil, "psk_id_hash", nil)
    if err != nil {
        return (nil, err)
    }
    let mutable info_hash: [byte] = nil
    (info_hash, err) = kdf.labeled_extract(sid, nil, "info_hash", info)
    if err != nil {
        return (nil, err)
    }
    let mutable ks_context = [0].extend(psk_id_hash)
    ks_context = ks_context.extend(info_hash)
    let mutable secret: [byte] = nil
    (secret, err) = kdf.labeled_extract(sid, shared_secret, "secret", nil)
    if err != nil {
        return (nil, err)
    }
    let mutable key: [byte] = nil
    (key, err) = kdf.labeled_expand(sid, secret, "key", ks_context, aead.key_size() as uint16)
    if err != nil {
        return (nil, err)
    }
    let mutable a: cipher::AEAD = nil
    (a, err) = aead.aead(key)
    if err != nil {
        return (nil, err)
    }
    let mutable base_nonce: [byte] = nil
    (base_nonce, err) = kdf.labeled_expand(sid, secret, "base_nonce", ks_context, aead.nonce_size() as uint16)
    if err != nil {
        return (nil, err)
    }
    let mutable exp_secret: [byte] = nil
    (exp_secret, err) = kdf.labeled_expand(sid, secret, "exp", ks_context, kdf.size() as uint16)
    if err != nil {
        return (nil, err)
    }
    let export_item = function(exporter_context: string, length: uint16) -> ([byte], Error) {
        return kdf.labeled_expand(sid, exp_secret, "sec", exporter_context as [byte], length)
    }
    return (&Context { aead: a, suite_id: sid, export: export_item, base_nonce: base_nonce }, nil)
}

// new_sender returns a sending HPKE context for the provided KEM encapsulation
// key (i.e. the public key), and using the ciphersuite defined by the
// combination of KEM, KDF, and AEAD.
// The info parameter is additional public information that must match between
// sender and recipient.
// The returned enc ciphertext can be used to instantiate a matching receiving
// HPKE context with the corresponding KEM decapsulation key.
export function new_sender(pk: PublicKey, kdf: KDF, aead: AEAD, info: [byte]) -> ([byte], &Sender, Error) {
    let mutable err: Error = nil
    let mutable shared_secret: [byte] = nil
    let mutable encapsulated_key: [byte] = nil
    (shared_secret, encapsulated_key, err) = pk.encap()
    if err != nil {
        return (nil, nil, err)
    }
    let mutable context: &Context = nil
    (context, err) = new_context(shared_secret, pk.kem().id(), kdf, aead, info)
    if err != nil {
        return (nil, nil, err)
    }
    return (encapsulated_key, &Sender { context: context }, nil)
}

// new_recipient returns a receiving HPKE context for the provided KEM
// decapsulation key (i.e. the secret key), and using the ciphersuite defined by
// the combination of KEM, KDF, and AEAD.
// The enc parameter must have been produced by a matching sending HPKE context
// with the corresponding KEM encapsulation key. The info parameter is
// additional public information that must match between sender and recipient.
export function new_recipient(enc: [byte], k: PrivateKey, kdf: KDF, aead: AEAD, info: [byte]) -> (&Recipient, Error) {
    let (shared_secret, mutable err) = k.decap(enc)
    if err != nil {
        return (nil, err)
    }
    let mutable context: &Context = nil
    (context, err) = new_context(shared_secret, k.kem().id(), kdf, aead, info)
    if err != nil {
        return (nil, err)
    }
    return (&Recipient { context: context }, nil)
}

// Sender.seal encrypts the provided plaintext, optionally binding to the additional
// public data aad.
// Seal uses incrementing counters for each call, and Open on the receiving side
// must be called in the same order as Seal.
export function (mutable s: &Sender).seal(aad: [byte], plaintext: [byte]) -> ([byte], Error) {
    if s.context.aead == nil {
        return (nil, errors::new("export-only instantiation"))
    }
    let ciphertext = s.context.aead.seal(nil, s.context.next_nonce(), plaintext, aad)
    s.context.seq_num += 1
    return (ciphertext, nil)
}

// seal instantiates a single-use HPKE sending HPKE context like `new_sender`,
// and then encrypts the provided plaintext like `Sender.seal` (with no aad).
// Seal returns the concatenation of the encapsulated key and the ciphertext.
export function seal(pk: PublicKey, kdf: KDF, aead: AEAD, info: [byte], plaintext: [byte]) -> ([byte], Error) {
    let (enc, mutable s, mutable err) = new_sender(pk, kdf, aead, info)
    if err != nil {
        return (nil, err)
    }
    let mutable ct: [byte] = nil
    (ct, err) = s.seal(nil, plaintext)
    if err != nil {
        return (nil, err)
    }
    return (enc.extend(ct), nil)
}

// Sender.export produces a secret value derived from the shared key between sender and
// recipient. length must be at most 65,535.
export function (s: &Sender).export(exporter_context: string, length: integer) -> ([byte], Error) {
    if length < 0 or length > 0xFFFF {
        return (nil, errors::new("invalid length"))
    }
    return s.context.export(exporter_context, length as uint16)
}

// Recipient.open decrypts the provided ciphertext, optionally binding to the additional
// public data aad, or returns an error if decryption fails.
// Open uses incrementing counters for each successful call, and must be called
// in the same order as Seal on the sending side.
export function (mutable r: &Recipient).open(aad: [byte], ciphertext: [byte]) -> ([byte], Error) {
    if r.context.aead == nil {
        return (nil, errors::new("export-only instantiation"))
    }
    let (plaintext, err) = r.context.aead.open(nil, r.context.next_nonce(), ciphertext, aad)
    if err != nil {
        return (nil, err)
    }
    r.context.seq_num += 1
    return (plaintext, nil)
}

// open instantiates a single-use HPKE receiving HPKE context like `new_recipient`,
// and then decrypts the provided ciphertext like `Recipient.open` (with no aad).
// ciphertext must be the concatenation of the encapsulated key and the actual ciphertext.
export function open(k: PrivateKey, kdf: KDF, aead: AEAD, info: [byte], mutable ciphertext: [byte]) -> ([byte], Error) {
    let enc_size = k.kem().enc_size()
    if ciphertext.length() < enc_size {
        return (nil, errors::new("ciphertext too short"))
    }
    let mutable enc: [byte] = nil
    (enc, ciphertext) = (ciphertext[..<enc_size], ciphertext[enc_size..])
    let (mutable r, err) = new_recipient(enc, k, kdf, aead, info)
    if err != nil {
        return (nil, err)
    }
    return r.open(nil, ciphertext)
}

// Recipient.export produces a secret value derived from the shared key between sender and
// recipient. length must be at most 65,535.
export function (r: &Recipient).export(exporter_context: string, length: integer) -> ([byte], Error) {
    if length < 0 or length > 0xFFFF {
        return (nil, errors::new("invalid length"))
    }
    return r.context.export(exporter_context, length as uint16)
}

function (ctx: &Context).next_nonce() -> [byte] {
    let mutable nonce = ([byte])::with_length(ctx.aead.nonce_size())
    byteorder::be_put_uint64(nonce[nonce.length() - 8..], ctx.seq_num)
    for i in 0..<ctx.base_nonce.length() {
        nonce[i] ^= ctx.base_nonce[i]
    }
    return nonce
}

function suite_id(kem_id: uint16, kdf_id: uint16, aead_id: uint16) -> [byte] {
    let mutable suite_id = ([byte])::with_capacity(4 + 2 + 2 + 2)
    suite_id = suite_id.extend("HPKE" as [byte])
    suite_id = byteorder::be_append_uint16(suite_id, kem_id)
    suite_id = byteorder::be_append_uint16(suite_id, kdf_id)
    suite_id = byteorder::be_append_uint16(suite_id, aead_id)
    return suite_id
}
