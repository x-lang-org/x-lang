// Copyright 2024 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/crypto/hpke/hpke_test.go
module hpke

import bytes
import crypto.ecdh
import crypto.mlkem
import crypto.mlkem.mlkemtest
import crypto.sha3
import encoding.hex
import encoding.json
import fmt
import io
import os
import testing

export function example() {
    let kem = mlkem768_x25519()
    let kdf = hkdfsha256()
    let aead = aes256_gcm()
    let mutable recipient_private_key: PrivateKey = nil
    let mutable public_key_bytes: [byte] = nil
    {
        let (k, err) = kem.generate_key()
        if err != nil {
            panic(err)
        }
        recipient_private_key = k
        public_key_bytes = k.public_key().bytes()
    }
    let mutable ciphertext: [byte] = nil
    {
        let (public_key, mutable err) = kem.new_public_key(public_key_bytes)
        if err != nil {
            panic(err)
        }
        let message = "|-()-|" as [byte]
        let mutable ct: [byte] = nil
        (ct, err) = seal(public_key, kdf, aead, "example" as [byte], message)
        if err != nil {
            panic(err)
        }
        ciphertext = ct
    }
    {
        let (plaintext, err) = open(recipient_private_key, kdf, aead, "example" as [byte], ciphertext)
        if err != nil {
            panic(err)
        }
        fmt::printf("Decrypted message: %s\n", plaintext)
    }
}

export function test_round_trip(mutable t: &testing::T) {
    let kems: [KEM] = [
        dhkem(ecdh::p256()), dhkem(ecdh::p384()), dhkem(ecdh::p521()), dhkem(ecdh::x25519()),
        mlkem768(), mlkem1024(), mlkem768_p256(), mlkem1024_p384(), mlkem768_x25519()
    ]
    let kdfs: [KDF] = [hkdfsha256(), hkdfsha384(), hkdfsha512(), shake128(), shake256()]
    let aeads: [AEAD] = [aes128_gcm(), aes256_gcm(), cha_cha20_poly1305()]
    for kem in kems {
        t.run(fmt::sprintf("KEM_%04x", kem.id()), function(mutable t: &testing::T) {
            let (k, mutable err) = kem.generate_key()
            if err != nil {
                t.common.fatal(err)
            }
            let mutable kb: [byte] = nil
            (kb, err) = k.bytes()
            if err != nil {
                t.common.fatal(err)
            }
            let mutable kk: PrivateKey = nil
            (kk, err) = kem.new_private_key(kb)
            if err != nil {
                t.common.fatal(err)
            }
            {
                let (got, err) = kk.bytes()
                if err != nil {
                    t.common.fatal(err)
                } else if not bytes::equal(got, kb) {
                    t.common.errorf("re-serialized key mismatch: got %x, want %x", got, kb)
                }
            }
            let mutable pk: PublicKey = nil
            (pk, err) = kem.new_public_key(k.public_key().bytes())
            if err != nil {
                t.common.fatal(err)
            }
            {
                let got = pk.bytes()
                if not bytes::equal(got, k.public_key().bytes()) {
                    t.common.errorf("re-serialized public key mismatch: got %x, want %x", got, k.public_key().bytes())
                }
            }
            for kdf in kdfs {
                t.run(fmt::sprintf("KDF_%04x", kdf.id()), function(mutable t: &testing::T) {
                    for aead in aeads {
                        t.run(fmt::sprintf("AEAD_%04x", aead.id()), function(mutable t: &testing::T) {
                            let (mutable c, mutable err) = seal(pk, kdf, aead, "info" as [byte], "plaintext" as [byte])
                            if err != nil {
                                t.common.fatal(err)
                            }
                            let mutable p: [byte] = nil
                            (p, err) = open(kk, kdf, aead, "info" as [byte], c)
                            if err != nil {
                                t.common.fatal(err)
                            }
                            if not bytes::equal(p, "plaintext" as [byte]) {
                                t.common.errorf("unexpected plaintext: got %x, want %x", p, "plaintext" as [byte])
                            }
                            (p, err) = open(kk, kdf, aead, "wrong" as [byte], c)
                            if err == nil {
                                t.common.errorf("expected error when opening with wrong info, got plaintext %x", p)
                            }
                            c[c.length() - 1] ^= 0xFF
                            (p, err) = open(kk, kdf, aead, "info" as [byte], c)
                            if err == nil {
                                t.common.errorf("expected error when opening with corrupted ciphertext, got plaintext %x", p)
                            }
                            (c, err) = seal(k.public_key(), kdf, aead, nil, nil)
                            if err != nil {
                                t.common.fatal(err)
                            }
                            (p, err) = open(k, kdf, aead, nil, c)
                            if err != nil {
                                t.common.fatal(err)
                            }
                            if p.length() != 0 {
                                t.common.errorf("unexpected plaintext: got %x, want empty", p)
                            }
                            let pad_slice = function(b: [byte]) -> [byte] {
                                let mutable s = ([byte])::with_length_and_capacity(b.length(), b.length() + 2000)
                                s.copy_from(b)
                                {
                                    let mutable i = b.length()
                                    while i < s.capacity() {
                                        s[..<s.capacity()][i] = 0xAA
                                        i += 1
                                    }
                                }
                                return s[..<b.length()]
                            }
                            let check_slice = function(name: string, s: [byte]) {
                                {
                                    let mutable i = s.length()
                                    while i < s.capacity() {
                                        if s[..<s.capacity()][i] != 0xAA {
                                            t.common.errorf("%s: modified byte at index %d beyond slice length", name, i)
                                            return
                                        }
                                        i += 1
                                    }
                                }
                            }
                            let info_s = pad_slice("info" as [byte])
                            let plaintext_s = pad_slice("plaintext" as [byte])
                            (c, err) = seal(pk, kdf, aead, info_s, plaintext_s)
                            if err != nil {
                                t.common.fatal(err)
                            }
                            check_slice("Seal info", info_s)
                            check_slice("Seal plaintext", plaintext_s)
                            let info_o = pad_slice("info" as [byte])
                            let ciphertext_o = pad_slice(c)
                            (p, err) = open(kk, kdf, aead, info_o, ciphertext_o)
                            if err != nil {
                                t.common.fatalf("Open with large capacity slices failed: %v", err)
                            }
                            if not bytes::equal(p, "plaintext" as [byte]) {
                                t.common.errorf("unexpected plaintext: got %x, want %x", p, "plaintext" as [byte])
                            }
                            check_slice("Open info", info_o)
                            check_slice("Open ciphertext", ciphertext_o)
                            let info_sender = pad_slice("info" as [byte])
                            let mutable enc: [byte] = nil
                            let mutable sender: &Sender = nil
                            (enc, sender, err) = new_sender(pk, kdf, aead, info_sender)
                            if err != nil {
                                t.common.fatal(err)
                            }
                            check_slice("NewSender info", info_sender)
                            let aad_seal = pad_slice("aad" as [byte])
                            let plaintext_seal = pad_slice("plaintext" as [byte])
                            let mutable ct: [byte] = nil
                            (ct, err) = sender.seal(aad_seal, plaintext_seal)
                            if err != nil {
                                t.common.fatal(err)
                            }
                            check_slice("Sender.Seal aad", aad_seal)
                            check_slice("Sender.Seal plaintext", plaintext_seal)
                            let info_recipient = pad_slice("info" as [byte])
                            let enc_padded = pad_slice(enc)
                            let mutable recipient: &Recipient = nil
                            (recipient, err) = new_recipient(enc_padded, kk, kdf, aead, info_recipient)
                            if err != nil {
                                t.common.fatal(err)
                            }
                            check_slice("NewRecipient info", info_recipient)
                            check_slice("NewRecipient enc", enc_padded)
                            let aad_open = pad_slice("aad" as [byte])
                            let ct_padded = pad_slice(ct)
                            (p, err) = recipient.open(aad_open, ct_padded)
                            if err != nil {
                                t.common.fatalf("Recipient.Open failed: %v", err)
                            }
                            if not bytes::equal(p, "plaintext" as [byte]) {
                                t.common.errorf("unexpected plaintext: got %x, want %x", p, "plaintext" as [byte])
                            }
                            check_slice("Recipient.Open aad", aad_open)
                            check_slice("Recipient.Open ciphertext", ct_padded)
                        })
                    }
                })
            }
        })
    }
}

function must_decode_hex(mutable t: &testing::T, in: string) -> [byte] {
    t.common.helper()
    let (b, err) = hex::decode_string(in)
    if err != nil {
        t.common.fatal(err)
    }
    return b
}

export function test_vectors(mutable t: &testing::T) {
    t.run("rfc9180", function(t: &testing::T) {
        test_vectors_inner(t, "rfc9180")
    })
    t.run("hpke-pq", function(t: &testing::T) {
        test_vectors_inner(t, "hpke-pq")
    })
}

function test_vectors_inner(mutable t: &testing::T, name: string) {
    let (vectors_json, err) = os::read_file("testdata/" + name + ".json")
    if err != nil {
        t.common.fatal(err)
    }
    let mutable vectors: [struct { export mode: uint16, export kem: uint16, export kdf: uint16, export aead: uint16, export info: string, export ikm_e: string, export ikm_r: string, export sk_rm: string, export pk_rm: string, export enc: string, export encryptions: [struct { export aad: string, export ct: string, export nonce: string, export pt: string }], export exports: [struct { export context: string, export l: integer, export value: string }], export acc_encryptions: string, export acc_exports: string }] = nil
    {
        let err = json::unmarshal(vectors_json, &vectors)
        if err != nil {
            t.common.fatal(err)
        }
    }
    for vector in vectors {
        let name = fmt::sprintf("mode %04x kem %04x kdf %04x aead %04x", vector.mode, vector.kem, vector.kdf, vector.aead)
        t.run(name, function(mutable t: &testing::T) {
            if vector.mode != 0 {
                t.common.skip("only mode 0 (base) is supported")
            }
            if vector.kem == 0x0021 {
                t.common.skip("KEM 0x0021 (DHKEM(X448)) not supported")
            }
            if vector.kem == 0x0040 {
                t.common.skip("KEM 0x0040 (ML-KEM-512) not supported")
            }
            if vector.kdf == 0x0012 or vector.kdf == 0x0013 {
                t.common.skipf("TurboSHAKE KDF not supported")
            }
            let (kdf, mutable err) = new_kdf(vector.kdf)
            if err != nil {
                t.common.fatal(err)
            }
            if kdf.id() != vector.kdf {
                t.common.errorf("unexpected KDF ID: got %04x, want %04x", kdf.id(), vector.kdf)
            }
            let mutable aead: AEAD = nil
            (aead, err) = new_aead(vector.aead)
            if err != nil {
                t.common.fatal(err)
            }
            if aead.id() != vector.aead {
                t.common.errorf("unexpected AEAD ID: got %04x, want %04x", aead.id(), vector.aead)
            }
            let mutable kem: KEM = nil
            (kem, err) = new_kem(vector.kem)
            if err != nil {
                t.common.fatal(err)
            }
            if kem.id() != vector.kem {
                t.common.errorf("unexpected KEM ID: got %04x, want %04x", kem.id(), vector.kem)
            }
            let pub_key_bytes = must_decode_hex(t, vector.pk_rm)
            let mutable kem_sender: PublicKey = nil
            (kem_sender, err) = kem.new_public_key(pub_key_bytes)
            if err != nil {
                t.common.fatal(err)
            }
            if kem_sender.kem() != kem {
                t.common.errorf("unexpected KEM from sender: got %04x, want %04x", kem_sender.kem().id(), kem.id())
            }
            if not bytes::equal(kem_sender.bytes(), pub_key_bytes) {
                t.common.errorf("unexpected KEM bytes: got %x, want %x", kem_sender.bytes(), pub_key_bytes)
            }
            let ikm_e = must_decode_hex(t, vector.ikm_e)
            setup_derandomized_encap(t, ikm_e, kem_sender)
            let info = must_decode_hex(t, vector.info)
            let mutable encap: [byte] = nil
            let mutable sender: &Sender = nil
            (encap, sender, err) = new_sender(kem_sender, kdf, aead, info)
            if err != nil {
                t.common.fatal(err)
            }
            if encap.length() != kem.enc_size() {
                t.common.errorf("unexpected encapsulated key size: got %d, want %d", encap.length(), kem.enc_size())
            }
            let expected_encap = must_decode_hex(t, vector.enc)
            if not bytes::equal(encap, expected_encap) {
                t.common.errorf("unexpected encapsulated key, got: %x, want %x", encap, expected_encap)
            }
            let priv_key_bytes = must_decode_hex(t, vector.sk_rm)
            let mutable kem_recipient: PrivateKey = nil
            (kem_recipient, err) = kem.new_private_key(priv_key_bytes)
            if err != nil {
                t.common.fatal(err)
            }
            if kem_recipient.kem() != kem {
                t.common.errorf("unexpected KEM from recipient: got %04x, want %04x", kem_recipient.kem().id(), kem.id())
            }
            let mutable kem_recipient_bytes: [byte] = nil
            (kem_recipient_bytes, err) = kem_recipient.bytes()
            if err != nil {
                t.common.fatal(err)
            }
            if not bytes::equal(kem_recipient_bytes, priv_key_bytes) and vector.kem != dhkem(ecdh::x25519()).id() {
                t.common.errorf("unexpected KEM bytes: got %x, want %x", kem_recipient_bytes, priv_key_bytes)
            }
            if vector.kem == dhkem(ecdh::x25519()).id() {
                let (kem2, mutable err) = kem.new_private_key(kem_recipient_bytes)
                if err != nil {
                    t.common.fatal(err)
                }
                let mutable kem_recipient_bytes2: [byte] = nil
                (kem_recipient_bytes2, err) = kem2.bytes()
                if err != nil {
                    t.common.fatal(err)
                }
                if not bytes::equal(kem_recipient_bytes2, kem_recipient_bytes) {
                    t.common.errorf("X25519 re-serialized key differs: got %x, want %x", kem_recipient_bytes2, kem_recipient_bytes)
                }
                if not bytes::equal(kem2.public_key().bytes(), pub_key_bytes) {
                    t.common.errorf("X25519 re-derived public key differs: got %x, want %x", kem2.public_key().bytes(), pub_key_bytes)
                }
            }
            if not bytes::equal(kem_recipient.public_key().bytes(), pub_key_bytes) {
                t.common.errorf("unexpected KEM sender bytes: got %x, want %x", kem_recipient.public_key().bytes(), pub_key_bytes)
            }
            let ikm = must_decode_hex(t, vector.ikm_r)
            let mutable deriv_recipient: PrivateKey = nil
            (deriv_recipient, err) = kem.derive_key_pair(ikm)
            if err != nil {
                t.common.fatal(err)
            }
            let mutable deriv_recipient_bytes: [byte] = nil
            (deriv_recipient_bytes, err) = deriv_recipient.bytes()
            if err != nil {
                t.common.fatal(err)
            }
            if not bytes::equal(deriv_recipient_bytes, priv_key_bytes) and vector.kem != dhkem(ecdh::x25519()).id() {
                t.common.errorf("unexpected KEM bytes from seed: got %x, want %x", deriv_recipient_bytes, priv_key_bytes)
            }
            if not bytes::equal(deriv_recipient.public_key().bytes(), pub_key_bytes) {
                t.common.errorf("unexpected KEM sender bytes from seed: got %x, want %x", deriv_recipient.public_key().bytes(), pub_key_bytes)
            }
            let mutable recipient: &Recipient = nil
            (recipient, err) = new_recipient(encap, kem_recipient, kdf, aead, info)
            if err != nil {
                t.common.fatal(err)
            }
            if aead != export_only() and vector.acc_encryptions.length() != 0 {
                let source = sha3::new_shake128()
                let mutable sink = sha3::new_shake128()
                for _ in 0..<1000 {
                    let aad = draw_random_input(t, source)
                    let plaintext = draw_random_input(t, source)
                    let (ciphertext, mutable err) = sender.seal(aad, plaintext)
                    if err != nil {
                        t.common.fatal(err)
                    }
                    sink.write(ciphertext)
                    let mutable got: [byte] = nil
                    (got, err) = recipient.open(aad, ciphertext)
                    if err != nil {
                        t.common.fatal(err)
                    }
                    if not bytes::equal(got, plaintext) {
                        t.common.errorf("unexpected plaintext: got %x want %x", got, plaintext)
                    }
                }
                let encryptions = ([byte])::with_length(16)
                sink.read(encryptions)
                let expected_encryptions = must_decode_hex(t, vector.acc_encryptions)
                if not bytes::equal(encryptions, expected_encryptions) {
                    t.common.errorf("unexpected accumulated encryptions, got: %x, want %x", encryptions, expected_encryptions)
                }
            } else if aead != export_only() {
                for enc in vector.encryptions {
                    let aad = must_decode_hex(t, enc.aad)
                    let plaintext = must_decode_hex(t, enc.pt)
                    let expected_ciphertext = must_decode_hex(t, enc.ct)
                    let (ciphertext, mutable err) = sender.seal(aad, plaintext)
                    if err != nil {
                        t.common.fatal(err)
                    }
                    if not bytes::equal(ciphertext, expected_ciphertext) {
                        t.common.errorf("unexpected ciphertext, got: %x, want %x", ciphertext, expected_ciphertext)
                    }
                    let mutable got: [byte] = nil
                    (got, err) = recipient.open(aad, ciphertext)
                    if err != nil {
                        t.common.fatal(err)
                    }
                    if not bytes::equal(got, plaintext) {
                        t.common.errorf("unexpected plaintext: got %x want %x", got, plaintext)
                    }
                }
            } else {
                {
                    let (_, err) = sender.seal(nil, nil)
                    if err == nil {
                        t.common.error("expected error from Seal with export-only AEAD")
                    }
                }
                {
                    let (_, err) = recipient.open(nil, nil)
                    if err == nil {
                        t.common.error("expected error from Open with export-only AEAD")
                    }
                }
            }
            if vector.acc_exports.length() != 0 {
                let source = sha3::new_shake128()
                let mutable sink = sha3::new_shake128()
                for l in 0..<1000 {
                    let context = draw_random_input(t, source) as string
                    let (value, mutable err) = sender.export(context, l)
                    if err != nil {
                        t.common.fatal(err)
                    }
                    sink.write(value)
                    let mutable got: [byte] = nil
                    (got, err) = recipient.export(context, l)
                    if err != nil {
                        t.common.fatal(err)
                    }
                    if not bytes::equal(got, value) {
                        t.common.errorf("recipient: unexpected exported secret: got %x want %x", got, value)
                    }
                }
                let exports = ([byte])::with_length(16)
                sink.read(exports)
                let expected_exports = must_decode_hex(t, vector.acc_exports)
                if not bytes::equal(exports, expected_exports) {
                    t.common.errorf("unexpected accumulated exports, got: %x, want %x", exports, expected_exports)
                }
            } else {
                for exp in vector.exports {
                    let context = must_decode_hex(t, exp.context) as string
                    let expected_value = must_decode_hex(t, exp.value)
                    let (value, mutable err) = sender.export(context, exp.l)
                    if err != nil {
                        t.common.fatal(err)
                    }
                    if not bytes::equal(value, expected_value) {
                        t.common.errorf("unexpected exported value, got: %x, want %x", value, expected_value)
                    }
                    let mutable got: [byte] = nil
                    (got, err) = recipient.export(context, exp.l)
                    if err != nil {
                        t.common.fatal(err)
                    }
                    if not bytes::equal(got, value) {
                        t.common.errorf("recipient: unexpected exported secret: got %x want %x", got, value)
                    }
                }
            }
        })
    }
}

function draw_random_input(mutable t: &testing::T, r: io::Reader) -> [byte] {
    t.common.helper()
    let l = ([byte])::with_length(1)
    {
        let (_, err) = r.read(l)
        if err != nil {
            t.common.fatal(err)
        }
    }
    let n = l[0] as integer
    let b = ([byte])::with_length(n)
    {
        let (_, err) = r.read(b)
        if err != nil {
            t.common.fatal(err)
        }
    }
    return b
}

function setup_derandomized_encap(mutable t: &testing::T, rand_bytes: [byte], pk: PublicKey) {
    t.common.cleanup(function() {
        testing_only_generate_key = nil
        testing_only_encapsulate = nil
    })
    when pk.kem() is {
        dhkem(ecdh::p256()) | dhkem(ecdh::p384()) | dhkem(ecdh::p521()) | dhkem(ecdh::x25519()) => {
            let (r, err) = pk.kem().derive_key_pair(rand_bytes)
            if err != nil {
                t.common.fatal(err)
            }
            testing_only_generate_key = function() -> &ecdh::PrivateKey {
                return assert_as<&ecdh::PrivateKey>((assert_as<&DhKEMPrivateKey>(r)).priv)
            }
        }
        mlkem768_inner => {
            let pq = assert_as<&mlkem::EncapsulationKey768>((assert_as<&MlkemPublicKey>(pk)).pq)
            testing_only_encapsulate = function() -> ([byte], [byte]) {
                let (ss, ct, err) = mlkemtest::encapsulate768(pq, rand_bytes)
                if err != nil {
                    t.common.fatal(err)
                }
                return (ss, ct)
            }
        }
        mlkem1024_inner => {
            let pq = assert_as<&mlkem::EncapsulationKey1024>((assert_as<&MlkemPublicKey>(pk)).pq)
            testing_only_encapsulate = function() -> ([byte], [byte]) {
                let (ss, ct, err) = mlkemtest::encapsulate1024(pq, rand_bytes)
                if err != nil {
                    t.common.fatal(err)
                }
                return (ss, ct)
            }
        }
        mlkem768_x25519_inner => {
            let pq_rand = rand_bytes[..<32]
            let t_rand = rand_bytes[32..]
            let pq = assert_as<&mlkem::EncapsulationKey768>((assert_as<&HybridPublicKey>(pk)).pq)
            let (k, err) = ecdh::x25519().new_private_key(t_rand)
            if err != nil {
                t.common.fatal(err)
            }
            testing_only_generate_key = function() -> &ecdh::PrivateKey {
                return k
            }
            testing_only_encapsulate = function() -> ([byte], [byte]) {
                let (ss, ct, err) = mlkemtest::encapsulate768(pq, pq_rand)
                if err != nil {
                    t.common.fatal(err)
                }
                return (ss, ct)
            }
        }
        mlkem768_p256_inner => {
            let pq_rand = rand_bytes[..<32]
            let t_rand = rand_bytes[32..<64]
            let pq = assert_as<&mlkem::EncapsulationKey768>((assert_as<&HybridPublicKey>(pk)).pq)
            let (k, err) = ecdh::p256().new_private_key(t_rand)
            if err != nil {
                t.common.fatal(err)
            }
            testing_only_generate_key = function() -> &ecdh::PrivateKey {
                return k
            }
            testing_only_encapsulate = function() -> ([byte], [byte]) {
                let (ss, ct, err) = mlkemtest::encapsulate768(pq, pq_rand)
                if err != nil {
                    t.common.fatal(err)
                }
                return (ss, ct)
            }
        }
        mlkem1024_p384_inner => {
            let pq_rand = rand_bytes[..<32]
            let t_rand = rand_bytes[32..]
            let pq = assert_as<&mlkem::EncapsulationKey1024>((assert_as<&HybridPublicKey>(pk)).pq)
            let (k, err) = ecdh::p384().new_private_key(t_rand)
            if err != nil {
                t.common.fatal(err)
            }
            testing_only_generate_key = function() -> &ecdh::PrivateKey {
                return k
            }
            testing_only_encapsulate = function() -> ([byte], [byte]) {
                let (ss, ct, err) = mlkemtest::encapsulate1024(pq, pq_rand)
                if err != nil {
                    t.common.fatal(err)
                }
                return (ss, ct)
            }
        }
        _ => {
            t.common.fatalf("unsupported KEM %04x", pk.kem().id())
        }
    }
}

export function test_singletons(mutable t: &testing::T) {
    if hkdfsha256() != hkdfsha256() {
        t.common.error("HKDFSHA256() != HKDFSHA256()")
    }
    if hkdfsha384() != hkdfsha384() {
        t.common.error("HKDFSHA384() != HKDFSHA384()")
    }
    if hkdfsha512() != hkdfsha512() {
        t.common.error("HKDFSHA512() != HKDFSHA512()")
    }
    if aes128_gcm() != aes128_gcm() {
        t.common.error("AES128GCM() != AES128GCM()")
    }
    if aes256_gcm() != aes256_gcm() {
        t.common.error("AES256GCM() != AES256GCM()")
    }
    if cha_cha20_poly1305() != cha_cha20_poly1305() {
        t.common.error("ChaCha20Poly1305() != ChaCha20Poly1305()")
    }
    if export_only() != export_only() {
        t.common.error("ExportOnly() != ExportOnly()")
    }
    if dhkem(ecdh::p256()) != dhkem(ecdh::p256()) {
        t.common.error("DHKEM(P-256) != DHKEM(P-256)")
    }
    if dhkem(ecdh::p384()) != dhkem(ecdh::p384()) {
        t.common.error("DHKEM(P-384) != DHKEM(P-384)")
    }
    if dhkem(ecdh::p521()) != dhkem(ecdh::p521()) {
        t.common.error("DHKEM(P-521) != DHKEM(P-521)")
    }
    if dhkem(ecdh::x25519()) != dhkem(ecdh::x25519()) {
        t.common.error("DHKEM(X25519) != DHKEM(X25519)")
    }
    if mlkem768() != mlkem768() {
        t.common.error("MLKEM768() != MLKEM768()")
    }
    if mlkem1024() != mlkem1024() {
        t.common.error("MLKEM1024() != MLKEM1024()")
    }
    if mlkem768_x25519() != mlkem768_x25519() {
        t.common.error("MLKEM768X25519() != MLKEM768X25519()")
    }
    if mlkem768_p256() != mlkem768_p256() {
        t.common.error("MLKEM768P256() != MLKEM768P256()")
    }
    if mlkem1024_p384() != mlkem1024_p384() {
        t.common.error("MLKEM1024P384() != MLKEM1024P384()")
    }
}
