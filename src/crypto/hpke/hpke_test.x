// Copyright 2024 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.1 — src/crypto/hpke/hpke_test.x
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
        let (ct, _re_0_1) = seal(public_key, kdf, aead, "example" as [byte], message)
        err = _re_0_1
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
                t.fatal(err)
            }
            let (kb, _re_1_1) = k.bytes()
            err = _re_1_1
            if err != nil {
                t.fatal(err)
            }
            let (kk, _re_2_1) = kem.new_private_key(kb)
            err = _re_2_1
            if err != nil {
                t.fatal(err)
            }
            {
                let (got, err) = kk.bytes()
                if err != nil {
                    t.fatal(err)
                } else if not bytes::equal(got, kb) {
                    t.errorf("re-serialized key mismatch: got %x, want %x", got, kb)
                }
            }
            let (pk, _re_3_1) = kem.new_public_key(k.public_key().bytes())
            err = _re_3_1
            if err != nil {
                t.fatal(err)
            }
            {
                let got = pk.bytes()
                if not bytes::equal(got, k.public_key().bytes()) {
                    t.errorf("re-serialized public key mismatch: got %x, want %x", got, k.public_key().bytes())
                }
            }
            for kdf in kdfs {
                t.run(fmt::sprintf("KDF_%04x", kdf.id()), function(mutable t: &testing::T) {
                    for aead in aeads {
                        t.run(fmt::sprintf("AEAD_%04x", aead.id()), function(mutable t: &testing::T) {
                            let (mutable c, mutable err) = seal(pk, kdf, aead, "info" as [byte], "plaintext" as [byte])
                            if err != nil {
                                t.fatal(err)
                            }
                            let (mutable p, _re_4_1) = open(kk, kdf, aead, "info" as [byte], c)
                            err = _re_4_1
                            if err != nil {
                                t.fatal(err)
                            }
                            if not bytes::equal(p, "plaintext" as [byte]) {
                                t.errorf("unexpected plaintext: got %x, want %x", p, "plaintext" as [byte])
                            }
                            (p, err) = open(kk, kdf, aead, "wrong" as [byte], c)
                            if err == nil {
                                t.errorf("expected error when opening with wrong info, got plaintext %x", p)
                            }
                            c[c.length() - 1] ^= 0xFF
                            (p, err) = open(kk, kdf, aead, "info" as [byte], c)
                            if err == nil {
                                t.errorf("expected error when opening with corrupted ciphertext, got plaintext %x", p)
                            }
                            (c, err) = seal(k.public_key(), kdf, aead, nil, nil)
                            if err != nil {
                                t.fatal(err)
                            }
                            (p, err) = open(k, kdf, aead, nil, c)
                            if err != nil {
                                t.fatal(err)
                            }
                            if p.length() != 0 {
                                t.errorf("unexpected plaintext: got %x, want empty", p)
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
                                            t.errorf("%s: modified byte at index %d beyond slice length", name, i)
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
                                t.fatal(err)
                            }
                            check_slice("Seal info", info_s)
                            check_slice("Seal plaintext", plaintext_s)
                            let info_o = pad_slice("info" as [byte])
                            let ciphertext_o = pad_slice(c)
                            (p, err) = open(kk, kdf, aead, info_o, ciphertext_o)
                            if err != nil {
                                t.fatalf("Open with large capacity slices failed: %v", err)
                            }
                            if not bytes::equal(p, "plaintext" as [byte]) {
                                t.errorf("unexpected plaintext: got %x, want %x", p, "plaintext" as [byte])
                            }
                            check_slice("Open info", info_o)
                            check_slice("Open ciphertext", ciphertext_o)
                            let info_sender = pad_slice("info" as [byte])
                            let (enc, mutable sender, _re_5_2) = new_sender(pk, kdf, aead, info_sender)
                            err = _re_5_2
                            if err != nil {
                                t.fatal(err)
                            }
                            check_slice("NewSender info", info_sender)
                            let aad_seal = pad_slice("aad" as [byte])
                            let plaintext_seal = pad_slice("plaintext" as [byte])
                            let (ct, _re_6_1) = sender.seal(aad_seal, plaintext_seal)
                            err = _re_6_1
                            if err != nil {
                                t.fatal(err)
                            }
                            check_slice("Sender.Seal aad", aad_seal)
                            check_slice("Sender.Seal plaintext", plaintext_seal)
                            let info_recipient = pad_slice("info" as [byte])
                            let enc_padded = pad_slice(enc)
                            let (mutable recipient, _re_7_1) = new_recipient(enc_padded, kk, kdf, aead, info_recipient)
                            err = _re_7_1
                            if err != nil {
                                t.fatal(err)
                            }
                            check_slice("NewRecipient info", info_recipient)
                            check_slice("NewRecipient enc", enc_padded)
                            let aad_open = pad_slice("aad" as [byte])
                            let ct_padded = pad_slice(ct)
                            (p, err) = recipient.open(aad_open, ct_padded)
                            if err != nil {
                                t.fatalf("Recipient.Open failed: %v", err)
                            }
                            if not bytes::equal(p, "plaintext" as [byte]) {
                                t.errorf("unexpected plaintext: got %x, want %x", p, "plaintext" as [byte])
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
    t.helper()
    let (b, err) = hex::decode_string(in)
    if err != nil {
        t.fatal(err)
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
        t.fatal(err)
    }
    let mutable vectors: [struct { export mode: uint16 `json:"mode"`, export kem: uint16 `json:"kem_id"`, export kdf: uint16 `json:"kdf_id"`, export aead: uint16 `json:"aead_id"`, export info: string `json:"info"`, export ikm_e: string `json:"ikmE"`, export ikm_r: string `json:"ikmR"`, export sk_rm: string `json:"skRm"`, export pk_rm: string `json:"pkRm"`, export enc: string `json:"enc"`, export encryptions: [struct { export aad: string `json:"aad"`, export ct: string `json:"ct"`, export nonce: string `json:"nonce"`, export pt: string `json:"pt"` }] `json:"encryptions"`, export exports: [struct { export context: string `json:"exporter_context"`, export l: integer `json:"L"`, export value: string `json:"exported_value"` }] `json:"exports"`, export acc_encryptions: string `json:"encryptions_accumulated"`, export acc_exports: string `json:"exports_accumulated"` }] = nil
    {
        let err = json::unmarshal(vectors_json, &vectors)
        if err != nil {
            t.fatal(err)
        }
    }
    for vector in vectors {
        let name = fmt::sprintf("mode %04x kem %04x kdf %04x aead %04x", vector.mode, vector.kem, vector.kdf, vector.aead)
        t.run(name, function(mutable t: &testing::T) {
            if vector.mode != 0 {
                t.skip("only mode 0 (base) is supported")
            }
            if vector.kem == 0x0021 {
                t.skip("KEM 0x0021 (DHKEM(X448)) not supported")
            }
            if vector.kem == 0x0040 {
                t.skip("KEM 0x0040 (ML-KEM-512) not supported")
            }
            if vector.kdf == 0x0012 or vector.kdf == 0x0013 {
                t.skipf("TurboSHAKE KDF not supported")
            }
            let (kdf, mutable err) = new_kdf(vector.kdf)
            if err != nil {
                t.fatal(err)
            }
            if kdf.id() != vector.kdf {
                t.errorf("unexpected KDF ID: got %04x, want %04x", kdf.id(), vector.kdf)
            }
            let (aead, _re_8_1) = new_aead(vector.aead)
            err = _re_8_1
            if err != nil {
                t.fatal(err)
            }
            if aead.id() != vector.aead {
                t.errorf("unexpected AEAD ID: got %04x, want %04x", aead.id(), vector.aead)
            }
            let (kem, _re_9_1) = new_kem(vector.kem)
            err = _re_9_1
            if err != nil {
                t.fatal(err)
            }
            if kem.id() != vector.kem {
                t.errorf("unexpected KEM ID: got %04x, want %04x", kem.id(), vector.kem)
            }
            let pub_key_bytes = must_decode_hex(t, vector.pk_rm)
            let (kem_sender, _re_10_1) = kem.new_public_key(pub_key_bytes)
            err = _re_10_1
            if err != nil {
                t.fatal(err)
            }
            if kem_sender.kem() != kem {
                t.errorf("unexpected KEM from sender: got %04x, want %04x", kem_sender.kem().id(), kem.id())
            }
            if not bytes::equal(kem_sender.bytes(), pub_key_bytes) {
                t.errorf("unexpected KEM bytes: got %x, want %x", kem_sender.bytes(), pub_key_bytes)
            }
            let ikm_e = must_decode_hex(t, vector.ikm_e)
            setup_derandomized_encap(t, ikm_e, kem_sender)
            let info = must_decode_hex(t, vector.info)
            let (encap, mutable sender, _re_11_2) = new_sender(kem_sender, kdf, aead, info)
            err = _re_11_2
            if err != nil {
                t.fatal(err)
            }
            if encap.length() != kem.enc_size() {
                t.errorf("unexpected encapsulated key size: got %d, want %d", encap.length(), kem.enc_size())
            }
            let expected_encap = must_decode_hex(t, vector.enc)
            if not bytes::equal(encap, expected_encap) {
                t.errorf("unexpected encapsulated key, got: %x, want %x", encap, expected_encap)
            }
            let priv_key_bytes = must_decode_hex(t, vector.sk_rm)
            let (kem_recipient, _re_12_1) = kem.new_private_key(priv_key_bytes)
            err = _re_12_1
            if err != nil {
                t.fatal(err)
            }
            if kem_recipient.kem() != kem {
                t.errorf("unexpected KEM from recipient: got %04x, want %04x", kem_recipient.kem().id(), kem.id())
            }
            let (kem_recipient_bytes, _re_13_1) = kem_recipient.bytes()
            err = _re_13_1
            if err != nil {
                t.fatal(err)
            }
            if not bytes::equal(kem_recipient_bytes, priv_key_bytes) and vector.kem != dhkem(ecdh::x25519()).id() {
                t.errorf("unexpected KEM bytes: got %x, want %x", kem_recipient_bytes, priv_key_bytes)
            }
            if vector.kem == dhkem(ecdh::x25519()).id() {
                let (kem2, mutable err) = kem.new_private_key(kem_recipient_bytes)
                if err != nil {
                    t.fatal(err)
                }
                let (kem_recipient_bytes2, _re_14_1) = kem2.bytes()
                err = _re_14_1
                if err != nil {
                    t.fatal(err)
                }
                if not bytes::equal(kem_recipient_bytes2, kem_recipient_bytes) {
                    t.errorf("X25519 re-serialized key differs: got %x, want %x", kem_recipient_bytes2, kem_recipient_bytes)
                }
                if not bytes::equal(kem2.public_key().bytes(), pub_key_bytes) {
                    t.errorf("X25519 re-derived public key differs: got %x, want %x", kem2.public_key().bytes(), pub_key_bytes)
                }
            }
            if not bytes::equal(kem_recipient.public_key().bytes(), pub_key_bytes) {
                t.errorf("unexpected KEM sender bytes: got %x, want %x", kem_recipient.public_key().bytes(), pub_key_bytes)
            }
            let ikm = must_decode_hex(t, vector.ikm_r)
            let (deriv_recipient, _re_15_1) = kem.derive_key_pair(ikm)
            err = _re_15_1
            if err != nil {
                t.fatal(err)
            }
            let (deriv_recipient_bytes, _re_16_1) = deriv_recipient.bytes()
            err = _re_16_1
            if err != nil {
                t.fatal(err)
            }
            if not bytes::equal(deriv_recipient_bytes, priv_key_bytes) and vector.kem != dhkem(ecdh::x25519()).id() {
                t.errorf("unexpected KEM bytes from seed: got %x, want %x", deriv_recipient_bytes, priv_key_bytes)
            }
            if not bytes::equal(deriv_recipient.public_key().bytes(), pub_key_bytes) {
                t.errorf("unexpected KEM sender bytes from seed: got %x, want %x", deriv_recipient.public_key().bytes(), pub_key_bytes)
            }
            let (mutable recipient, _re_17_1) = new_recipient(encap, kem_recipient, kdf, aead, info)
            err = _re_17_1
            if err != nil {
                t.fatal(err)
            }
            if aead != export_only() and vector.acc_encryptions.length() != 0 {
                let source = sha3::new_shake128()
                let mutable sink = sha3::new_shake128()
                for _ in 0..<1000 {
                    let aad = draw_random_input(t, source)
                    let plaintext = draw_random_input(t, source)
                    let (ciphertext, mutable err) = sender.seal(aad, plaintext)
                    if err != nil {
                        t.fatal(err)
                    }
                    sink.write(ciphertext)
                    let (got, _re_18_1) = recipient.open(aad, ciphertext)
                    err = _re_18_1
                    if err != nil {
                        t.fatal(err)
                    }
                    if not bytes::equal(got, plaintext) {
                        t.errorf("unexpected plaintext: got %x want %x", got, plaintext)
                    }
                }
                let encryptions = ([byte])::with_length(16)
                sink.read(encryptions)
                let expected_encryptions = must_decode_hex(t, vector.acc_encryptions)
                if not bytes::equal(encryptions, expected_encryptions) {
                    t.errorf("unexpected accumulated encryptions, got: %x, want %x", encryptions, expected_encryptions)
                }
            } else if aead != export_only() {
                for enc in vector.encryptions {
                    let aad = must_decode_hex(t, enc.aad)
                    let plaintext = must_decode_hex(t, enc.pt)
                    let expected_ciphertext = must_decode_hex(t, enc.ct)
                    let (ciphertext, mutable err) = sender.seal(aad, plaintext)
                    if err != nil {
                        t.fatal(err)
                    }
                    if not bytes::equal(ciphertext, expected_ciphertext) {
                        t.errorf("unexpected ciphertext, got: %x, want %x", ciphertext, expected_ciphertext)
                    }
                    let (got, _re_19_1) = recipient.open(aad, ciphertext)
                    err = _re_19_1
                    if err != nil {
                        t.fatal(err)
                    }
                    if not bytes::equal(got, plaintext) {
                        t.errorf("unexpected plaintext: got %x want %x", got, plaintext)
                    }
                }
            } else {
                {
                    let (_, err) = sender.seal(nil, nil)
                    if err == nil {
                        t.error("expected error from Seal with export-only AEAD")
                    }
                }
                {
                    let (_, err) = recipient.open(nil, nil)
                    if err == nil {
                        t.error("expected error from Open with export-only AEAD")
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
                        t.fatal(err)
                    }
                    sink.write(value)
                    let (got, _re_20_1) = recipient.export(context, l)
                    err = _re_20_1
                    if err != nil {
                        t.fatal(err)
                    }
                    if not bytes::equal(got, value) {
                        t.errorf("recipient: unexpected exported secret: got %x want %x", got, value)
                    }
                }
                let exports = ([byte])::with_length(16)
                sink.read(exports)
                let expected_exports = must_decode_hex(t, vector.acc_exports)
                if not bytes::equal(exports, expected_exports) {
                    t.errorf("unexpected accumulated exports, got: %x, want %x", exports, expected_exports)
                }
            } else {
                for exp in vector.exports {
                    let context = must_decode_hex(t, exp.context) as string
                    let expected_value = must_decode_hex(t, exp.value)
                    let (value, mutable err) = sender.export(context, exp.l)
                    if err != nil {
                        t.fatal(err)
                    }
                    if not bytes::equal(value, expected_value) {
                        t.errorf("unexpected exported value, got: %x, want %x", value, expected_value)
                    }
                    let (got, _re_21_1) = recipient.export(context, exp.l)
                    err = _re_21_1
                    if err != nil {
                        t.fatal(err)
                    }
                    if not bytes::equal(got, value) {
                        t.errorf("recipient: unexpected exported secret: got %x want %x", got, value)
                    }
                }
            }
        })
    }
}

function draw_random_input(mutable t: &testing::T, r: io::Reader) -> [byte] {
    t.helper()
    let l = ([byte])::with_length(1)
    {
        let (_, err) = r.read(l)
        if err != nil {
            t.fatal(err)
        }
    }
    let n = l[0] as integer
    let b = ([byte])::with_length(n)
    {
        let (_, err) = r.read(b)
        if err != nil {
            t.fatal(err)
        }
    }
    return b
}

function setup_derandomized_encap(mutable t: &testing::T, rand_bytes: [byte], pk: PublicKey) {
    t.cleanup(function() {
        testing_only_generate_key = nil
        testing_only_encapsulate = nil
    })
    when pk.kem() is {
        dhkem(ecdh::p256()) | dhkem(ecdh::p384()) | dhkem(ecdh::p521()) | dhkem(ecdh::x25519()) => {
            let (r, err) = pk.kem().derive_key_pair(rand_bytes)
            if err != nil {
                t.fatal(err)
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
                    t.fatal(err)
                }
                return (ss, ct)
            }
        }
        mlkem1024_inner => {
            let pq = assert_as<&mlkem::EncapsulationKey1024>((assert_as<&MlkemPublicKey>(pk)).pq)
            testing_only_encapsulate = function() -> ([byte], [byte]) {
                let (ss, ct, err) = mlkemtest::encapsulate1024(pq, rand_bytes)
                if err != nil {
                    t.fatal(err)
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
                t.fatal(err)
            }
            testing_only_generate_key = function() -> &ecdh::PrivateKey {
                return k
            }
            testing_only_encapsulate = function() -> ([byte], [byte]) {
                let (ss, ct, err) = mlkemtest::encapsulate768(pq, pq_rand)
                if err != nil {
                    t.fatal(err)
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
                t.fatal(err)
            }
            testing_only_generate_key = function() -> &ecdh::PrivateKey {
                return k
            }
            testing_only_encapsulate = function() -> ([byte], [byte]) {
                let (ss, ct, err) = mlkemtest::encapsulate768(pq, pq_rand)
                if err != nil {
                    t.fatal(err)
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
                t.fatal(err)
            }
            testing_only_generate_key = function() -> &ecdh::PrivateKey {
                return k
            }
            testing_only_encapsulate = function() -> ([byte], [byte]) {
                let (ss, ct, err) = mlkemtest::encapsulate1024(pq, pq_rand)
                if err != nil {
                    t.fatal(err)
                }
                return (ss, ct)
            }
        }
        _ => {
            t.fatalf("unsupported KEM %04x", pk.kem().id())
        }
    }
}

export function test_singletons(mutable t: &testing::T) {
    if hkdfsha256() != hkdfsha256() {
        t.error("HKDFSHA256() != HKDFSHA256()")
    }
    if hkdfsha384() != hkdfsha384() {
        t.error("HKDFSHA384() != HKDFSHA384()")
    }
    if hkdfsha512() != hkdfsha512() {
        t.error("HKDFSHA512() != HKDFSHA512()")
    }
    if aes128_gcm() != aes128_gcm() {
        t.error("AES128GCM() != AES128GCM()")
    }
    if aes256_gcm() != aes256_gcm() {
        t.error("AES256GCM() != AES256GCM()")
    }
    if cha_cha20_poly1305() != cha_cha20_poly1305() {
        t.error("ChaCha20Poly1305() != ChaCha20Poly1305()")
    }
    if export_only() != export_only() {
        t.error("ExportOnly() != ExportOnly()")
    }
    if dhkem(ecdh::p256()) != dhkem(ecdh::p256()) {
        t.error("DHKEM(P-256) != DHKEM(P-256)")
    }
    if dhkem(ecdh::p384()) != dhkem(ecdh::p384()) {
        t.error("DHKEM(P-384) != DHKEM(P-384)")
    }
    if dhkem(ecdh::p521()) != dhkem(ecdh::p521()) {
        t.error("DHKEM(P-521) != DHKEM(P-521)")
    }
    if dhkem(ecdh::x25519()) != dhkem(ecdh::x25519()) {
        t.error("DHKEM(X25519) != DHKEM(X25519)")
    }
    if mlkem768() != mlkem768() {
        t.error("MLKEM768() != MLKEM768()")
    }
    if mlkem1024() != mlkem1024() {
        t.error("MLKEM1024() != MLKEM1024()")
    }
    if mlkem768_x25519() != mlkem768_x25519() {
        t.error("MLKEM768X25519() != MLKEM768X25519()")
    }
    if mlkem768_p256() != mlkem768_p256() {
        t.error("MLKEM768P256() != MLKEM768P256()")
    }
    if mlkem1024_p384() != mlkem1024_p384() {
        t.error("MLKEM1024P384() != MLKEM1024P384()")
    }
}
