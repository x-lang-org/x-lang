// Copyright 2016 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/crypto/ed25519/ed25519_test.go
module ed25519

import bufio
import bytes
import compress.gzip
import crypto
import crypto.internal.cryptotest
import crypto.rand
import crypto.sha512
import encoding.hex
import log
import os
import strings
import testing

export function example_ed25519ctx() {
    let (pub, priv, mutable err) = generate_key(nil)
    if err != nil {
        log::fatal(err)
    }
    let msg = "The quick brown fox jumps over the lazy dog" as [byte]
    let mutable sig: [byte] = nil
    (sig, err) = priv.sign(nil, msg, &Options { context: "Example_ed25519ctx" })
    if err != nil {
        log::fatal(err)
    }
    {
        let err = verify_with_options(pub, msg, sig, &Options { context: "Example_ed25519ctx" })
        if err != nil {
            log::fatal("invalid signature")
        }
    }
}

export function test_generate_key(mutable t: &testing::T) {
    let (public, private, mutable err) = generate_key(nil)
    if err != nil {
        t.common.fatal(err)
    }
    if public.length() != PUBLIC_KEY_SIZE {
        t.common.errorf("public key has the wrong size: %d", public.length())
    }
    if private.length() != PRIVATE_KEY_SIZE {
        t.common.errorf("private key has the wrong size: %d", private.length())
    }
    if not bytes::equal(assert_as<PublicKey>(private.public()), public) {
        t.common.errorf("public key doesn't match private key")
    }
    let from_seed = new_key_from_seed(private.seed())
    if not bytes::equal(private, from_seed) {
        t.common.errorf("recreating key pair from seed gave different private key")
    }
    let mutable k2: PrivateKey = nil
    (_, k2, err) = generate_key(nil)
    if err != nil {
        t.common.fatal(err)
    }
    if bytes::equal(private, k2) {
        t.common.errorf("GenerateKey returned the same private key twice")
    }
    let mutable k3: PrivateKey = nil
    (_, k3, err) = generate_key(rand::reader)
    if err != nil {
        t.common.fatal(err)
    }
    if bytes::equal(private, k3) {
        t.common.errorf("GenerateKey returned the same private key twice")
    }
    let seed = ([byte])::with_length(SEED_SIZE)
    rand::read(seed)
    let mutable k4: PrivateKey = nil
    (_, k4, err) = generate_key(bytes::new_reader(seed))
    if err != nil {
        t.common.fatal(err)
    }
    let k4n = new_key_from_seed(seed)
    if not bytes::equal(k4, k4n) {
        t.common.errorf("GenerateKey with seed gave different private key")
    }
}

struct ZeroReader {}

export function (ZeroReader).read(buf: [byte]) -> (integer, Error) {
    buf.clear()
    return (buf.length(), nil)
}

export function test_sign_verify(mutable t: &testing::T) {
    let zero = ZeroReader {}
    let (public, private, _) = generate_key(zero)
    let message = "test message" as [byte]
    let sig = sign(private, message)
    if not verify(public, message, sig) {
        t.common.errorf("valid signature rejected")
    }
    let wrong_message = "wrong message" as [byte]
    if verify(public, wrong_message, sig) {
        t.common.errorf("signature of different message accepted")
    }
}

export function test_sign_verify_hashed(mutable t: &testing::T) {
    let (key, _) = hex::decode_string("833fe62409237b9d62ec77587520911e9a759cec1d19755b7da901b96dca3d42ec172b93ad5e563bf4932c70e1245034c35467ef2efd4d64ebf819683467e2bf")
    let (expected_sig, _) = hex::decode_string("98a70222f0b8121aa9d30f813d683f809e462b469c7ff87639499bb94e6dae4131f85042463c2a355a2003d062adf5aaa10b8c61e636062aaad11c2a26083406")
    let (message, _) = hex::decode_string("616263")
    let private = key as PrivateKey
    let public = assert_as<PublicKey>(private.public())
    let hash = sha512::sum512(message)
    let (mutable sig, mutable err) = private.sign(nil, hash[..], crypto::SHA512)
    if err != nil {
        t.common.fatal(err)
    }
    if not bytes::equal(sig, expected_sig) {
        t.common.error("signature doesn't match test vector")
    }
    (sig, err) = private.sign(nil, hash[..], &Options { hash: crypto::SHA512 })
    if err != nil {
        t.common.fatal(err)
    }
    if not bytes::equal(sig, expected_sig) {
        t.common.error("signature doesn't match test vector")
    }
    {
        let err = verify_with_options(public, hash[..], sig, &Options { hash: crypto::SHA512 })
        if err != nil {
            t.common.errorf("valid signature rejected: %v", err)
        }
    }
    {
        let err = verify_with_options(public, hash[..], sig, &Options { hash: crypto::SHA256 })
        if err == nil {
            t.common.errorf("expected error for wrong hash")
        }
    }
    let wrong_hash = sha512::sum512("wrong message" as [byte])
    if verify_with_options(public, wrong_hash[..], sig, &Options { hash: crypto::SHA512 }) == nil {
        t.common.errorf("signature of different message accepted")
    }
    sig[0] ^= 0xff
    if verify_with_options(public, hash[..], sig, &Options { hash: crypto::SHA512 }) == nil {
        t.common.errorf("invalid signature accepted")
    }
    sig[0] ^= 0xff
    sig[SIGNATURE_SIZE - 1] ^= 0xff
    if verify_with_options(public, hash[..], sig, &Options { hash: crypto::SHA512 }) == nil {
        t.common.errorf("invalid signature accepted")
    }
    (sig, err) = private.sign(nil, hash[..], &Options { hash: crypto::SHA512, context: "123" })
    if err != nil {
        t.common.fatal(err)
    }
    {
        let err = verify_with_options(public, hash[..], sig, &Options { hash: crypto::SHA512, context: "123" })
        if err != nil {
            t.common.errorf("valid signature rejected: %v", err)
        }
    }
    {
        let err = verify_with_options(public, hash[..], sig, &Options { hash: crypto::SHA512, context: "321" })
        if err == nil {
            t.common.errorf("expected error for wrong context")
        }
    }
    {
        let err = verify_with_options(public, hash[..], sig, &Options { hash: crypto::SHA256, context: "123" })
        if err == nil {
            t.common.errorf("expected error for wrong hash")
        }
    }
}

export function test_sign_verify_context(mutable t: &testing::T) {
    let (key, _) = hex::decode_string("0305334e381af78f141cb666f6199f57bc3495335a256a95bd2a55bf546663f6dfc9425e4f968f7f0c29f0259cf5f9aed6851c2bb4ad8bfb860cfee0ab248292")
    let (expected_sig, _) = hex::decode_string("55a4cc2f70a54e04288c5f4cd1e45a7bb520b36292911876cada7323198dd87a8b36950b95130022907a7fb7c4e9b2d5f6cca685a587b4b21f4b888e4e7edb0d")
    let (message, _) = hex::decode_string("f726936d19c800494e3fdaff20b276a8")
    let context = "foo"
    let private = key as PrivateKey
    let public = assert_as<PublicKey>(private.public())
    let (mutable sig, err) = private.sign(nil, message, &Options { context: context })
    if err != nil {
        t.common.fatal(err)
    }
    if not bytes::equal(sig, expected_sig) {
        t.common.error("signature doesn't match test vector")
    }
    {
        let err = verify_with_options(public, message, sig, &Options { context: context })
        if err != nil {
            t.common.errorf("valid signature rejected: %v", err)
        }
    }
    if verify_with_options(public, "bar" as [byte], sig, &Options { context: context }) == nil {
        t.common.errorf("signature of different message accepted")
    }
    if verify_with_options(public, message, sig, &Options { context: "bar" }) == nil {
        t.common.errorf("signature with different context accepted")
    }
    sig[0] ^= 0xff
    if verify_with_options(public, message, sig, &Options { context: context }) == nil {
        t.common.errorf("invalid signature accepted")
    }
    sig[0] ^= 0xff
    sig[SIGNATURE_SIZE - 1] ^= 0xff
    if verify_with_options(public, message, sig, &Options { context: context }) == nil {
        t.common.errorf("invalid signature accepted")
    }
}

export function test_crypto_signer(mutable t: &testing::T) {
    let zero = ZeroReader {}
    let (public, private, _) = generate_key(zero)
    let signer = private as crypto::Signer
    let public_interface = signer.public()
    let (public2, ok) = try_as<PublicKey>(public_interface)
    if not ok {
        t.common.fatalf("expected PublicKey from Public() but got %T", public_interface)
    }
    if not bytes::equal(public, public2) {
        t.common.errorf("public keys do not match: original:%x vs Public():%x", public, public2)
    }
    let message = "message" as [byte]
    let no_hash: crypto::Hash = 0
    let (signature, mutable err) = signer.sign(zero, message, no_hash)
    if err != nil {
        t.common.fatalf("error from Sign(): %s", err)
    }
    let mutable signature2: [byte] = nil
    (signature2, err) = signer.sign(zero, message, &Options { hash: no_hash })
    if err != nil {
        t.common.fatalf("error from Sign(): %s", err)
    }
    if not bytes::equal(signature, signature2) {
        t.common.errorf("signatures keys do not match")
    }
    if not verify(public, message, signature) {
        t.common.errorf("Verify failed on signature from Sign()")
    }
}

export function test_equal(mutable t: &testing::T) {
    let (public, private, _) = generate_key(rand::reader)
    if not public.equal(public) {
        t.common.errorf("public key is not equal to itself: %q", public)
    }
    if not public.equal((private as crypto::Signer).public()) {
        t.common.errorf("private.Public() is not Equal to public: %q", public)
    }
    if not private.equal(private) {
        t.common.errorf("private key is not equal to itself: %q", private)
    }
    let (other_pub, other_priv, _) = generate_key(rand::reader)
    if public.equal(other_pub) {
        t.common.errorf("different public keys are Equal")
    }
    if private.equal(other_priv) {
        t.common.errorf("different private keys are Equal")
    }
}

export function test_golden(mutable t: &testing::T) {
    let (mutable test_data_z, mutable err) = os::open("testdata/sign.input.gz")
    if err != nil {
        t.common.fatal(err)
    }
    defer test_data_z.close()
    let mutable test_data: &gzip::Reader = nil
    (test_data, err) = gzip::new_reader(test_data_z)
    if err != nil {
        t.common.fatal(err)
    }
    defer test_data.close()
    let mutable scanner = bufio::new_scanner(test_data)
    let mutable line_no = 0
    while scanner.scan() {
        line_no += 1
        let line = scanner.text()
        let parts = strings::split(line, ":")
        if parts.length() != 5 {
            t.common.fatalf("bad number of parts on line %d", line_no)
        }
        let (priv_bytes, _) = hex::decode_string(parts[0])
        let (pub_key, _) = hex::decode_string(parts[1])
        let (msg, _) = hex::decode_string(parts[2])
        let (mutable sig, _) = hex::decode_string(parts[3])
        sig = sig[..<SIGNATURE_SIZE]
        {
            let l = pub_key.length()
            if l != PUBLIC_KEY_SIZE {
                t.common.fatalf("bad public key length on line %d: got %d bytes", line_no, l)
            }
        }
        let priv: [byte; 64] = ([byte; 64])::zero()
        priv[..].copy_from(priv_bytes)
        priv[32..].copy_from(pub_key)
        let sig2 = sign(priv[..], msg)
        if not bytes::equal(sig, sig2[..]) {
            t.common.errorf("different signature result on line %d: %x vs %x", line_no, sig, sig2)
        }
        if not verify(pub_key, msg, sig2) {
            t.common.errorf("signature failed to verify on line %d", line_no)
        }
        let priv2 = new_key_from_seed(priv[..<32])
        if not bytes::equal(priv[..], priv2) {
            t.common.errorf("recreating key pair gave different private key on line %d: %x vs %x", line_no, priv[..], priv2)
        }
        {
            let pub_key2 = assert_as<PublicKey>(priv2.public())
            if not bytes::equal(pub_key, pub_key2) {
                t.common.errorf("recreating key pair gave different public key on line %d: %x vs %x", line_no, pub_key, pub_key2)
            }
        }
        {
            let seed = priv2.seed()
            if not bytes::equal(priv[..<32], seed) {
                t.common.errorf("recreating key pair gave different seed on line %d: %x vs %x", line_no, priv[..<32], seed)
            }
        }
    }
    {
        let err = scanner.err()
        if err != nil {
            t.common.fatalf("error reading test data: %s", err)
        }
    }
}

export function test_malleability(mutable t: &testing::T) {
    let msg: [byte] = [0x54, 0x65, 0x73, 0x74]
    let sig: [byte] = [
        0x7c, 0x38, 0xe0, 0x26, 0xf2, 0x9e, 0x14, 0xaa, 0xbd, 0x05, 0x9a, 0x0f, 0x2d, 0xb8, 0xb0,
        0xcd, 0x78, 0x30, 0x40, 0x60, 0x9a, 0x8b, 0xe6, 0x84, 0xdb, 0x12, 0xf8, 0x2a, 0x27, 0x77,
        0x4a, 0xb0, 0x67, 0x65, 0x4b, 0xce, 0x38, 0x32, 0xc2, 0xd7, 0x6f, 0x8f, 0x6f, 0x5d, 0xaf,
        0xc0, 0x8d, 0x93, 0x39, 0xd4, 0xee, 0xf6, 0x76, 0x57, 0x33, 0x36, 0xa5, 0xc5, 0x1e, 0xb6,
        0xf9, 0x46, 0xb3, 0x1d
    ]
    let public_key: [byte] = [
        0x7d, 0x4d, 0x0e, 0x7f, 0x61, 0x53, 0xa6, 0x9b, 0x62, 0x42, 0xb5, 0x22, 0xab, 0xbe, 0xe6,
        0x85, 0xfd, 0xa4, 0x42, 0x0f, 0x88, 0x34, 0xb1, 0x08, 0xc3, 0xbd, 0xae, 0x36, 0x9e, 0xf5,
        0x49, 0xfa
    ]
    if verify(public_key, msg, sig) {
        t.common.fatal("non-canonical signature accepted")
    }
}

export function test_allocations(mutable t: &testing::T) {
    cryptotest::skip_test_allocations(t)
    let seed = ([byte])::with_length(SEED_SIZE)
    let priv = new_key_from_seed(seed)
    {
        let allocs = testing::allocs_per_run(100, function() {
            let message = "Hello, world!" as [byte]
            let pub = assert_as<PublicKey>(priv.public())
            let signature = sign(priv, message)
            if not verify(pub, message, signature) {
                t.common.fatal("signature didn't verify")
            }
        })
        if allocs > 0 {
            t.common.errorf("expected zero allocations, got %0.1f", allocs)
        }
    }
}

export function benchmark_key_generation(mutable b: &testing::B) {
    let zero = ZeroReader {}
    {
        let mutable i = 0
        while i < b.n {
            {
                let (_, _, err) = generate_key(zero)
                if err != nil {
                    b.common.fatal(err)
                }
            }
            i += 1
        }
    }
}

export function benchmark_new_key_from_seed(b: &testing::B) {
    let seed = ([byte])::with_length(SEED_SIZE)
    {
        let mutable i = 0
        while i < b.n {
            _ = new_key_from_seed(seed)
            i += 1
        }
    }
}

export function benchmark_signing(mutable b: &testing::B) {
    let zero = ZeroReader {}
    let (_, priv, err) = generate_key(zero)
    if err != nil {
        b.common.fatal(err)
    }
    let message = "Hello, world!" as [byte]
    b.reset_timer()
    {
        let mutable i = 0
        while i < b.n {
            sign(priv, message)
            i += 1
        }
    }
}

export function benchmark_verification(mutable b: &testing::B) {
    let zero = ZeroReader {}
    let (pub, priv, err) = generate_key(zero)
    if err != nil {
        b.common.fatal(err)
    }
    let message = "Hello, world!" as [byte]
    let signature = sign(priv, message)
    b.reset_timer()
    {
        let mutable i = 0
        while i < b.n {
            verify(pub, message, signature)
            i += 1
        }
    }
}
