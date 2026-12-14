// Copyright 2024 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// Package fipstest collects external tests that would ordinarily live in
// crypto/internal/fips140/... packages. That tree gets snapshot at each
// validation, while we want tests to evolve and still apply to all versions of
// the module. Also, we can't fix failing tests in a module snapshot, so we need
// to either minimize, skip, or remove them. Finally, the module needs to avoid
// importing internal packages like testenv and cryptotest to avoid locking in
// their APIs.
//
// Also, this package includes the ACVP and functional testing harnesses.

// Translated from go1.27.5 src/crypto/internal/fips140test/fips_test.go
module fipstest

import bytes
import crypto.internal.boring
import crypto.internal.cryptotest
import crypto.internal.fips140
import crypto.internal.fips140.aes
import crypto.internal.fips140.aes.gcm
import crypto.internal.fips140.check
import crypto.internal.fips140.drbg
import crypto.internal.fips140.ecdh
import crypto.internal.fips140.ecdsa
import crypto.internal.fips140.ed25519
import crypto.internal.fips140.hkdf
import crypto.internal.fips140.hmac
import crypto.internal.fips140.mlkem
import crypto.internal.fips140.pbkdf2
import crypto.internal.fips140.rsa
import crypto.internal.fips140.sha256
import crypto.internal.fips140.sha3
import crypto.internal.fips140.sha512
import crypto.internal.fips140.tls12
import crypto.internal.fips140.tls13
import crypto.rand
import encoding.hex
import runtime.debug
import strings
import testing

function module_status(mutable t: &testing::T) {
    if fips140::enabled {
        t.common.log("FIPS 140-3 mode enabled")
    } else {
        t.common.log("FIPS 140-3 mode not enabled")
    }
    t.common.logf("Module name: %s", fips140::name())
    t.common.logf("Module version: %s", fips140::version())
    if no_paapai {
        t.common.log("PAA/PAI disabled")
    } else {
        t.common.log("PAA/PAI enabled")
    }
    if check::verified {
        t.common.log("FIPS 140-3 integrity self-check succeeded")
    } else {
        t.common.log("FIPS 140-3 integrity self-check not succeeded")
    }
}

export function test_version(mutable t: &testing::T) {
    let (bi, ok) = debug::read_build_info()
    if not ok {
        t.common.skip("no build info")
    }
    for setting in bi.settings {
        if setting.key != "GOFIPS140" {
            continue
        }
        let mutable exp = setting.value
        (exp, _, _) = strings::cut(exp, "-")
        {
            let v = fips140::version()
            if v != exp {
                t.common.errorf("Version is %q, expected %q", v, exp)
            }
        }
        return
    }
    {
        let v = fips140::version()
        if v != "latest" {
            t.common.errorf("Version is %q, expected latest", v)
        }
    }
}

export function test_fips140(mutable t: &testing::T) {
    module_status(t)
    if boring::ENABLED {
        t.common.skip("Go+BoringCrypto shims prevent the service indicator from being set")
    }
    let aes_key = ([byte])::with_length(128 / 8)
    let aes_iv = ([byte])::with_length(aes::BLOCK_SIZE)
    let plaintext = "Go Cryptographic Module TestFIPS140 plaintext..." as [byte]
    let plaintext_sha256 = decode_hex(t, "06b2614e2ef315832b23f5d0ff70294d8ddd3889527dfbe75707fe41da929325")
    let plaintext_sha384 = decode_hex(t, "ad20990965f6caec69e016072881f80f049c0687554809901ec4c0988c3fec678c0926fe5661742185be968de6c4d9b2")
    let (aes_block, err) = aes::new(aes_key)
    fatal_if_err(t, err)
    test_fips140v126(t, plaintext)
    t.run("AES-CTR", function(mutable t: &testing::T) {
        ensure_service_indicator(t)
        let mutable ctr = aes::new_ctr(aes_block, aes_iv)
        let ciphertext = ([byte])::with_length(plaintext.length())
        ctr.xor_key_stream(ciphertext, plaintext)
        t.common.logf("AES-CTR ciphertext: %x", ciphertext)
        let out = ([byte])::with_length(plaintext.length())
        ctr = aes::new_ctr(aes_block, aes_iv)
        ctr.xor_key_stream(out, ciphertext)
        t.common.logf("AES-CTR decrypted plaintext: %s", out)
        if not bytes::equal(plaintext, out) {
            t.common.errorf("AES-CTR round trip failed")
        }
    })
    t.run("AES-CBC", function(mutable t: &testing::T) {
        ensure_service_indicator(t)
        let mutable cbc_enc = aes::new_cbc_encrypter(aes_block, aes_iv as [byte; 16])
        let ciphertext = ([byte])::with_length(plaintext.length())
        cbc_enc.crypt_blocks(ciphertext, plaintext)
        t.common.logf("AES-CBC ciphertext: %x", ciphertext)
        let mutable cbc_dec = aes::new_cbc_decrypter(aes_block, aes_iv as [byte; 16])
        let out = ([byte])::with_length(plaintext.length())
        cbc_dec.crypt_blocks(out, ciphertext)
        t.common.logf("AES-CBC decrypted plaintext: %s", out)
        if not bytes::equal(plaintext, out) {
            t.common.errorf("AES-CBC round trip failed")
        }
    })
    t.run("AES-GCM", function(mutable t: &testing::T) {
        ensure_service_indicator(t)
        let (mutable g, mutable err) = gcm::new(aes_block, 12, 16)
        fatal_if_err(t, err)
        let nonce = ([byte])::with_length(12)
        let ciphertext = ([byte])::with_length(plaintext.length() + g.overhead())
        gcm::seal_with_random_nonce(g, nonce, ciphertext, plaintext, nil)
        t.common.logf("AES-GCM ciphertext: %x", ciphertext)
        let mutable out: [byte] = nil
        (out, err) = g.open(nil, nonce, ciphertext, nil)
        fatal_if_err(t, err)
        t.common.logf("AES-GCM decrypted plaintext: %s", out)
        if not bytes::equal(plaintext, out) {
            t.common.errorf("AES-GCM round trip failed")
        }
    })
    t.run("Counter KDF", function(mutable t: &testing::T) {
        ensure_service_indicator(t)
        let mutable k = gcm::new_counter_kdf(aes_block)
        let context: [byte; 12] = [1, 2, 3, 4, 5, 6, 7, 8, 9, 10, 11, 12]
        let key = k.derive_key(0x01, context)
        t.common.logf("Counter KDF key: %x", key)
    })
    t.run("KAS-ECC-SSC ephemeralUnified", function(mutable t: &testing::T) {
        ensure_service_indicator(t)
        let (mutable k, mutable err) = ecdh::generate_key(ecdh::p256(), rand::reader)
        fatal_if_err(t, err)
        let pk = k.public_key()
        let mutable shared: [byte] = nil
        (shared, err) = ecdh::ecdh(ecdh::p256(), k, pk)
        fatal_if_err(t, err)
        t.common.logf("KAS-ECC-SSC shared secret: %x", shared)
    })
    t.run("ECDSA KeyGen, SigGen, SigVer", function(mutable t: &testing::T) {
        ensure_service_indicator(t)
        let (mutable k, mutable err) = ecdsa::generate_key(ecdsa::p256(), rand::reader)
        fatal_if_err(t, err)
        let mutable sig: &ecdsa::Signature = nil
        (sig, err) = ecdsa::sign(ecdsa::p256(), sha256::new, k, rand::reader, plaintext_sha256)
        fatal_if_err(t, err)
        t.common.logf("ECDSA signature: %x", sig)
        err = ecdsa::verify(ecdsa::p256(), k.public_key(), plaintext_sha256, sig)
        if err != nil {
            t.common.errorf("ECDSA signature verification failed")
        }
        (sig, err) = ecdsa::sign_deterministic(ecdsa::p256(), sha256::new, k, plaintext_sha256)
        fatal_if_err(t, err)
        t.common.logf("ECDSA deterministic signature: %x", sig)
        err = ecdsa::verify(ecdsa::p256(), k.public_key(), plaintext_sha256, sig)
        if err != nil {
            t.common.errorf("ECDSA deterministic signature verification failed")
        }
    })
    t.run("EDDSA KeyGen, SigGen, SigVer", function(mutable t: &testing::T) {
        ensure_service_indicator(t)
        let (mutable k, mutable err) = ed25519::generate_key()
        fatal_if_err(t, err)
        let sig = ed25519::sign(k, plaintext)
        t.common.logf("EDDSA signature: %x", sig)
        let mutable pk: &ed25519::PublicKey = nil
        (pk, err) = ed25519::new_public_key(k.public_key())
        fatal_if_err(t, err)
        err = ed25519::verify(pk, plaintext, sig)
        if err != nil {
            t.common.errorf("EDDSA signature verification failed")
        }
    })
    t.run("ctrDRBG", function(mutable t: &testing::T) {
        ensure_service_indicator(t)
        let mutable r = drbg::new_counter(plaintext as &[byte; 48])
        r.reseed(plaintext as &[byte; 48], plaintext as &[byte; 48])
        let out = ([byte])::with_length(16)
        r.generate(out, plaintext as &[byte; 48])
        t.common.logf("ctrDRBG output: %x", out)
    })
    t.run("HMAC", function(mutable t: &testing::T) {
        ensure_service_indicator(t)
        let mutable h = hmac::new(sha256::new, plaintext)
        h.write(plaintext)
        let out = h.sum(nil)
        t.common.logf("HMAC output: %x", out)
    })
    t.run("HMAC w/ Keccak-256 [NOT APPROVED]", function(mutable t: &testing::T) {
        cryptotest::must_minimum_fips140_module_version(t, "v1.28.0")
        ensure_service_indicator_false(t)
        let mutable h = hmac::new(sha3::new_legacy_keccak256, plaintext)
        h.write(plaintext)
        let out = h.sum(nil)
        t.common.logf("HMAC w/ Keccak-256 output: %x", out)
    })
    t.run("ML-KEM KeyGen, Encap, Decap", function(mutable t: &testing::T) {
        ensure_service_indicator(t)
        let (mutable k, mutable err) = mlkem::generate_key768()
        fatal_if_err(t, err)
        let (ss, c) = k.encapsulation_key().encapsulate()
        t.common.logf("ML-KEM encapsulation: %x", c)
        let mutable ss2: [byte] = nil
        (ss2, err) = k.decapsulate(c)
        fatal_if_err(t, err)
        t.common.logf("ML-KEM shared secret: %x", ss)
        if not bytes::equal(ss, ss2) {
            t.common.errorf("ML-KEM round trip failed")
        }
    })
    let mutable rsa_key: &rsa::PrivateKey = nil
    t.run("RSA KeyGen", function(mutable t: &testing::T) {
        ensure_service_indicator(t)
        let mutable err: Error = nil
        (rsa_key, err) = rsa::generate_key(rand::reader, 2048)
        fatal_if_err(t, err)
        t.common.log("RSA key generated")
    })
    t.run("RSA SigGen, SigVer PKCS 1.5", function(mutable t: &testing::T) {
        ensure_service_indicator(t)
        let (sig, mutable err) = rsa::sign_pkcs1v15(rsa_key, "SHA-256", plaintext_sha256)
        fatal_if_err(t, err)
        t.common.logf("RSA PKCS1v15 signature: %x", sig)
        err = rsa::verify_pkcs1v15(rsa_key.public_key(), "SHA-256", plaintext_sha256, sig)
        fatal_if_err(t, err)
    })
    t.run("RSA SigGen, SigVer PSS", function(mutable t: &testing::T) {
        ensure_service_indicator(t)
        let (sig, mutable err) = rsa::sign_pss(rand::reader, rsa_key, sha256::new(), plaintext_sha256, 16)
        fatal_if_err(t, err)
        t.common.logf("RSA PSS signature: %x", sig)
        err = rsa::verify_pss(rsa_key.public_key(), sha256::new(), plaintext_sha256, sig)
        fatal_if_err(t, err)
    })
    t.run("RSA SigGen PSS w/ Keccak-256 [NOT APPROVED]", function(mutable t: &testing::T) {
        cryptotest::must_minimum_fips140_module_version(t, "v1.28.0")
        ensure_service_indicator_false(t)
        let (sig, err) = rsa::sign_pss(rand::reader, rsa_key, sha3::new_legacy_keccak256(), plaintext_sha256, 16)
        fatal_if_err(t, err)
        t.common.logf("RSA PSS w/ Keccak-256 signature: %x", sig)
    })
    t.run("RSA KeyGen w/ small key [NOT APPROVED]", function(mutable t: &testing::T) {
        ensure_service_indicator_false(t)
        let (_, err) = rsa::generate_key(rand::reader, 512)
        fatal_if_err(t, err)
        t.common.log("RSA key generated")
    })
    t.run("KTS IFC OAEP", function(mutable t: &testing::T) {
        ensure_service_indicator(t)
        let (c, mutable err) = rsa::encrypt_oaep(sha256::new(), sha256::new(), rand::reader, rsa_key.public_key(), plaintext_sha256, nil)
        fatal_if_err(t, err)
        t.common.logf("RSA OAEP ciphertext: %x", c)
        let mutable out: [byte] = nil
        (out, err) = rsa::decrypt_oaep(sha256::new(), sha256::new(), rsa_key, c, nil)
        fatal_if_err(t, err)
        t.common.logf("RSA OAEP decrypted plaintext: %x", out)
        if not bytes::equal(plaintext_sha256, out) {
            t.common.errorf("RSA OAEP round trip failed")
        }
    })
    t.run("SHA2-224", function(mutable t: &testing::T) {
        ensure_service_indicator(t)
        let mutable h = sha256::new224()
        h.write(plaintext)
        let out = h.sum(nil)
        t.common.logf("SHA2-224 output: %x", out)
    })
    t.run("SHA2-256", function(mutable t: &testing::T) {
        ensure_service_indicator(t)
        let mutable h = sha256::new()
        h.write(plaintext)
        let out = h.sum(nil)
        t.common.logf("SHA2-256 output: %x", out)
    })
    t.run("SHA2-384", function(mutable t: &testing::T) {
        ensure_service_indicator(t)
        let mutable h = sha512::new384()
        h.write(plaintext)
        let out = h.sum(nil)
        t.common.logf("SHA2-384 output: %x", out)
    })
    t.run("SHA2-512", function(mutable t: &testing::T) {
        ensure_service_indicator(t)
        let mutable h = sha512::new()
        h.write(plaintext)
        let out = h.sum(nil)
        t.common.logf("SHA2-512 output: %x", out)
    })
    t.run("SHA2-512/224", function(mutable t: &testing::T) {
        ensure_service_indicator(t)
        let mutable h = sha512::new512_224()
        h.write(plaintext)
        let out = h.sum(nil)
        t.common.logf("SHA2-512/224 output: %x", out)
    })
    t.run("SHA2-512/256", function(mutable t: &testing::T) {
        ensure_service_indicator(t)
        let mutable h = sha512::new512_256()
        h.write(plaintext)
        let out = h.sum(nil)
        t.common.logf("SHA2-512/256 output: %x", out)
    })
    t.run("SHA3-224", function(mutable t: &testing::T) {
        ensure_service_indicator(t)
        let mutable h = sha3::new224()
        h.write(plaintext)
        let out = h.sum(nil)
        t.common.logf("SHA3-224 output: %x", out)
    })
    t.run("SHA3-256", function(mutable t: &testing::T) {
        ensure_service_indicator(t)
        let mutable h = sha3::new256()
        h.write(plaintext)
        let out = h.sum(nil)
        t.common.logf("SHA3-256 output: %x", out)
    })
    t.run("SHA3-384", function(mutable t: &testing::T) {
        ensure_service_indicator(t)
        let mutable h = sha3::new384()
        h.write(plaintext)
        let out = h.sum(nil)
        t.common.logf("SHA3-384 output: %x", out)
    })
    t.run("SHA3-512", function(mutable t: &testing::T) {
        ensure_service_indicator(t)
        let mutable h = sha3::new512()
        h.write(plaintext)
        let out = h.sum(nil)
        t.common.logf("SHA3-512 output: %x", out)
    })
    t.run("SHAKE-128", function(mutable t: &testing::T) {
        ensure_service_indicator(t)
        let mutable h = sha3::new_shake128()
        h.write(plaintext)
        let out = ([byte])::with_length(16)
        h.read(out)
        t.common.logf("SHAKE-128 output: %x", out)
    })
    t.run("SHAKE-256", function(mutable t: &testing::T) {
        ensure_service_indicator(t)
        let mutable h = sha3::new_shake256()
        h.write(plaintext)
        let out = ([byte])::with_length(16)
        h.read(out)
        t.common.logf("SHAKE-256 output: %x", out)
    })
    t.run("cSHAKE-128", function(mutable t: &testing::T) {
        ensure_service_indicator(t)
        let mutable h = sha3::new_c_shake128(nil, "test" as [byte])
        h.write(plaintext)
        let out = ([byte])::with_length(16)
        h.read(out)
        t.common.logf("cSHAKE-128 output: %x", out)
    })
    t.run("cSHAKE-256", function(mutable t: &testing::T) {
        ensure_service_indicator(t)
        let mutable h = sha3::new_c_shake256(nil, "test" as [byte])
        h.write(plaintext)
        let out = ([byte])::with_length(16)
        h.read(out)
        t.common.logf("cSHAKE-256 output: %x", out)
    })
    t.run("Keccak-256 [NOT APPROVED]", function(mutable t: &testing::T) {
        cryptotest::must_minimum_fips140_module_version(t, "v1.28.0")
        ensure_service_indicator_false(t)
        let mutable h = sha3::new_legacy_keccak256()
        h.write(plaintext)
        let out = h.sum(nil)
        t.common.logf("Keccak-256 output: %x", out)
    })
    t.run("KDA HKDF", function(mutable t: &testing::T) {
        ensure_service_indicator(t)
        let key = hkdf::key(sha256::new, plaintext_sha256, "salt" as [byte], "info", 16)
        t.common.logf("HKDF key: %x", key)
    })
    t.run("KDA OneStepNoCounter", function(mutable t: &testing::T) {
        ensure_service_indicator(t)
        let key = hkdf::extract(sha256::new, plaintext_sha256, "salt" as [byte])
        t.common.logf("KDA OneStepNoCounter key: %x", key)
    })
    t.run("Feedback KDF", function(mutable t: &testing::T) {
        ensure_service_indicator(t)
        let key = hkdf::expand(sha256::new, plaintext_sha256, "info", 16)
        t.common.logf("Feedback KDF key: %x", key)
    })
    t.run("PBKDF", function(mutable t: &testing::T) {
        ensure_service_indicator(t)
        let (key, err) = pbkdf2::key(sha256::new, "password", plaintext_sha256, 2, 16)
        fatal_if_err(t, err)
        t.common.logf("PBKDF key: %x", key)
    })
    t.run("KDF TLS v1.2 CVL", function(mutable t: &testing::T) {
        ensure_service_indicator(t)
        let key = tls12::master_secret(sha256::new, plaintext_sha256, "test" as [byte])
        t.common.logf("TLS v1.2 CVL Master Secret: %x", key)
    })
    t.run("KDF TLS v1.2 CVL SHA-384", function(mutable t: &testing::T) {
        cryptotest::must_minimum_fips140_module_version(t, "v1.28.0")
        ensure_service_indicator(t)
        let key = tls12::master_secret(sha512::new384, plaintext_sha384, "test" as [byte])
        t.common.logf("TLS v1.2 CVL SHA-384 Master Secret: %x", key)
    })
    t.run("KDF TLS v1.3 CVL", function(mutable t: &testing::T) {
        ensure_service_indicator(t)
        let mutable es = tls13::new_early_secret(sha256::new, plaintext_sha256)
        let mutable hs = es.handshake_secret(plaintext_sha256)
        let mutable ms = hs.master_secret()
        let client = ms.client_application_traffic_secret(sha256::new())
        let server = ms.server_application_traffic_secret(sha256::new())
        t.common.logf("TLS v1.3 CVL Application Traffic Secrets: client %x, server %x", client, server)
    })
}

function ensure_service_indicator(mutable t: &testing::T) {
    fips140::reset_service_indicator()
    t.common.cleanup(function() {
        if fips140::service_indicator() {
            t.common.logf("Service indicator is set")
        } else {
            t.common.errorf("Service indicator is not set")
        }
    })
}

function ensure_service_indicator_false(mutable t: &testing::T) {
    fips140::reset_service_indicator()
    t.common.cleanup(function() {
        if not fips140::service_indicator() {
            t.common.logf("Service indicator is not set")
        } else {
            t.common.errorf("Service indicator is set")
        }
    })
}

function fatal_if_err(mutable t: &testing::T, err: Error) {
    t.common.helper()
    if err != nil {
        t.common.fatal(err)
    }
}

function decode_hex(mutable t: &testing::T, mutable s: string) -> [byte] {
    t.common.helper()
    s = strings::replace_all(s, " ", "")
    let (b, err) = hex::decode_string(s)
    if err != nil {
        t.common.fatal(err)
    }
    return b
}
