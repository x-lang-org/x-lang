// Copyright 2024 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/crypto/internal/fips140test/xaes_test.go
module fipstest

import bytes
import crypto.internal.cryptotest
import crypto.internal.fips140.aes
import crypto.internal.fips140.aes.gcm
import crypto.internal.fips140.drbg
import crypto.internal.fips140.sha3
import encoding.hex
import runtime
import testing

export function test_xaes_allocations(mutable t: &testing::T) {
    if runtime::GOARCH == "ppc64" or runtime::GOARCH == "ppc64le" {
        t.common.skip("Test reports non-zero allocation count. See issue #70448")
    }
    cryptotest::skip_test_allocations(t)
    {
        let allocs = testing::allocs_per_run(100, function() {
            let key = ([byte])::with_length(32)
            let nonce = ([byte])::with_length(24)
            let plaintext = ([byte])::with_length(16)
            let aad = ([byte])::with_length(16)
            let mutable ciphertext = ([byte])::with_capacity(16 + 16)
            ciphertext = xaes_seal(ciphertext, key, nonce, plaintext, aad)
            {
                let (_, err) = xaes_open(plaintext[..<0], key, nonce, ciphertext, aad)
                if err != nil {
                    t.common.fatal(err)
                }
            }
        })
        if allocs > 0 {
            t.common.errorf("expected zero allocations, got %0.1f", allocs)
        }
    }
}

export function test_xaes(mutable t: &testing::T) {
    let key = bytes::repeat([0x01], 32)
    let plaintext = "XAES-256-GCM" as [byte]
    let additional_data = "c2sp.org/XAES-256-GCM" as [byte]
    let nonce = ([byte])::with_length(24)
    let ciphertext = ([byte])::with_length(plaintext.length() + 16)
    drbg::read(nonce[..<12])
    let (c, _) = aes::new(key)
    let k = gcm::new_counter_kdf(c).derive_key(0x58, nonce as [byte; 12])
    let (a, _) = aes::new(k[..])
    let (g, _) = gcm::new(a, 12, 16)
    gcm::seal_with_random_nonce(g, nonce[12..], ciphertext, plaintext, additional_data)
    let (got, err) = xaes_open(nil, key, nonce, ciphertext, additional_data)
    if err != nil {
        t.common.fatal(err)
    }
    if not bytes::equal(plaintext, got) {
        t.common.errorf("plaintext and got are not equal")
    }
}

function xaes_seal(dst: [byte], key: [byte], nonce: [byte], plaintext: [byte], additional_data: [byte]) -> [byte] {
    let (c, _) = aes::new(key)
    let k = gcm::new_counter_kdf(c).derive_key(0x58, nonce as [byte; 12])
    let n = nonce[12..]
    let (a, _) = aes::new(k[..])
    let (mutable g, _) = gcm::new(a, 12, 16)
    return g.seal(dst, n, plaintext, additional_data)
}

function xaes_open(dst: [byte], key: [byte], nonce: [byte], ciphertext: [byte], additional_data: [byte]) -> ([byte], Error) {
    let (c, _) = aes::new(key)
    let k = gcm::new_counter_kdf(c).derive_key(0x58, nonce as [byte; 12])
    let n = nonce[12..]
    let (a, _) = aes::new(k[..])
    let (mutable g, _) = gcm::new(a, 12, 16)
    return g.open(dst, n, ciphertext, additional_data)
}

export function test_xaes_vectors(mutable t: &testing::T) {
    let mutable key = bytes::repeat([0x01], 32)
    let nonce = "ABCDEFGHIJKLMNOPQRSTUVWX" as [byte]
    let plaintext = "XAES-256-GCM" as [byte]
    let mutable ciphertext = xaes_seal(nil, key, nonce, plaintext, nil)
    let mutable expected = "ce546ef63c9cc60765923609b33a9a1974e96e52daf2fcf7075e2271"
    {
        let got = hex::encode_to_string(ciphertext)
        if got != expected {
            t.common.errorf("got: %s", got)
        }
    }
    {
        let (decrypted, err) = xaes_open(nil, key, nonce, ciphertext, nil)
        if err != nil {
            t.common.fatal(err)
        } else if not bytes::equal(plaintext, decrypted) {
            t.common.errorf("plaintext and decrypted are not equal")
        }
    }
    key = bytes::repeat([0x03], 32)
    let aad = "c2sp.org/XAES-256-GCM" as [byte]
    ciphertext = xaes_seal(nil, key, nonce, plaintext, aad)
    expected = "986ec1832593df5443a179437fd083bf3fdb41abd740a21f71eb769d"
    {
        let got = hex::encode_to_string(ciphertext)
        if got != expected {
            t.common.errorf("got: %s", got)
        }
    }
    {
        let (decrypted, err) = xaes_open(nil, key, nonce, ciphertext, aad)
        if err != nil {
            t.common.fatal(err)
        } else if not bytes::equal(plaintext, decrypted) {
            t.common.errorf("plaintext and decrypted are not equal")
        }
    }
}

export function test_xaes_accumulated(mutable t: &testing::T) {
    let iterations = 10_000
    let expected = "e6b9edf2df6cec60c8cbd864e2211b597fb69a529160cd040d56c0c210081939"
    let mutable s = sha3::new_shake128()
    let mutable d = sha3::new_shake128()
    {
        let mutable i = 0
        while i < iterations {
            let key = ([byte])::with_length(32)
            s.read(key)
            let nonce = ([byte])::with_length(24)
            s.read(nonce)
            let len_byte = ([byte])::with_length(1)
            s.read(len_byte)
            let plaintext = ([byte])::with_length(len_byte[0] as integer)
            s.read(plaintext)
            s.read(len_byte)
            let aad = ([byte])::with_length(len_byte[0] as integer)
            s.read(aad)
            let ciphertext = xaes_seal(nil, key, nonce, plaintext, aad)
            let (decrypted, err) = xaes_open(nil, key, nonce, ciphertext, aad)
            if err != nil {
                t.common.fatal(err)
            }
            if not bytes::equal(plaintext, decrypted) {
                t.common.errorf("plaintext and decrypted are not equal")
            }
            d.write(ciphertext)
            i += 1
        }
    }
    {
        let got = hex::encode_to_string(d.sum(nil))
        if got != expected {
            t.common.errorf("got: %s", got)
        }
    }
}
