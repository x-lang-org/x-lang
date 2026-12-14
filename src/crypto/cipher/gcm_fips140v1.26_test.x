// Copyright 2025 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
//go:build !fips140v1.0

// Translated from go1.27.5 src/crypto/cipher/gcm_fips140v1.26_test.go
module cipher_test

import crypto.cipher
import crypto.internal.cryptotest
import crypto.internal.fips140
import crypto.internal.fips140.aes as fipsaes
import crypto.internal.fips140.aes.gcm
import encoding.binary
import math
import testing

export function test_gcm_nonces_fipsv126(mutable t: &testing::T) {
    if not fips140::enabled {
        cryptotest::rerun_with_fips140_enabled(t)
        return
    }
    let try_nonce = function(aead: cipher::AEAD, nonce: [byte]) -> boolean {
        fips140::reset_service_indicator()
        aead.seal(nil, nonce, "x" as [byte], nil)
        return fips140::service_indicator()
    }
    let expect_ok = function(mutable t: &testing::T, aead: cipher::AEAD, nonce: [byte]) {
        t.common.helper()
        if not try_nonce(aead, nonce) {
            t.common.errorf("expected service indicator true for %x", nonce)
        }
    }
    let expect_panic = function(mutable t: &testing::T, aead: cipher::AEAD, nonce: [byte]) {
        t.common.helper()
        defer function() {
            t.common.helper()
            if recover() == nil {
                t.common.errorf("expected panic for %x", nonce)
            }
        }()
        try_nonce(aead, nonce)
    }
    t.run("NewGCMWithXORCounterNonce", function(t: &testing::T) {
        let new_gcm = function() -> &gcm::GCMWithXORCounterNonce {
            let key = ([byte])::with_length(16)
            let (block, _) = fipsaes::new(key)
            let (aead, _) = gcm::new_gcm_with_xor_counter_nonce(block)
            return aead
        }
        let nonce = function(mask: [byte], counter: uint64) -> [byte] {
            let mutable nonce = ([byte])::with_length(12)
            nonce.copy_from(mask)
            let n = binary::big_endian.append_uint64(nil, counter)
            for (i, b) in n {
                nonce[4 + i] ^= b
            }
            return nonce
        }
        for mask in [decode_hex(t, "ffffffffffffffffffffffff"), decode_hex(t, "aabbccddeeff001122334455"), decode_hex(t, "000000000000000000000000")] {
            let mutable g = new_gcm()
            expect_ok(t, g, nonce(mask, 0))
            expect_ok(t, g, nonce(mask, 1))
            expect_ok(t, g, nonce(mask, 100))
            expect_panic(t, g, nonce(mask, 100))
            expect_panic(t, g, nonce(mask, 99))
            expect_ok(t, g, nonce(mask, math::MAX_UINT64 - 2))
            expect_ok(t, g, nonce(mask, math::MAX_UINT64 - 1))
            expect_panic(t, g, nonce(mask, math::MAX_UINT64))
            expect_panic(t, g, nonce(mask, 0))
            g = new_gcm()
            g.set_nonce_prefix_and_mask(mask)
            expect_ok(t, g, nonce(mask, 0xFFFFFFFF))
            expect_ok(t, g, nonce(mask, math::MAX_UINT64 - 2))
            expect_ok(t, g, nonce(mask, math::MAX_UINT64 - 1))
            expect_panic(t, g, nonce(mask, math::MAX_UINT64))
            expect_panic(t, g, nonce(mask, 0))
            g = new_gcm()
            g.set_nonce_prefix_and_mask(mask)
            expect_ok(t, g, nonce(mask, math::MAX_UINT64 - 1))
            expect_panic(t, g, nonce(mask, math::MAX_UINT64))
            expect_panic(t, g, nonce(mask, 0))
        }
    })
}
