// Copyright 2024 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/crypto/internal/fips140/ed25519/cast.go
module ed25519

import bytes
import crypto.internal.fips140
import crypto.internal.fips140.check as _
import errors
import sync

function fips_pct(k: &PrivateKey) {
    fips140::pct("Ed25519 sign and verify PCT", function() -> Error {
        return pairwise_test(k)
    })
}

// pairwise_test needs to be a top-level function declaration to let the calls
// inline and their allocations not escape.
function pairwise_test(mutable k: &PrivateKey) -> Error {
    let msg = "PCT" as [byte]
    let sig = sign(k, msg)
    let (pub, err) = new_public_key(k.public_key())
    if err != nil {
        return err
    }
    return verify(pub, msg, sig)
}

function sign_without_self_test(priv: &PrivateKey, message: [byte]) -> [byte] {
    let signature = ([byte])::with_length(SIGNATURE_SIZE)
    return sign_with_dom(signature, priv, message, DOM_PREFIX_PURE, "")
}

function verify_without_self_test(pub: &PublicKey, message: [byte], sig: [byte]) -> Error {
    return verify_with_dom(pub, message, sig, DOM_PREFIX_PURE, "")
}

let fips_self_test = sync::once_func(function() {
    fips140::cast("Ed25519 sign and verify", function() -> Error {
        let seed: [byte; 32] = [
            0x01, 0x02, 0x03, 0x04, 0x05, 0x06, 0x07, 0x08, 0x09, 0x0a, 0x0b, 0x0c, 0x0d, 0x0e, 0x0f,
            0x10, 0x11, 0x12, 0x13, 0x14, 0x15, 0x16, 0x17, 0x18, 0x19, 0x1a, 0x1b, 0x1c, 0x1d, 0x1e,
            0x1f, 0x20
        ]
        let msg = "CAST" as [byte]
        let want: [byte] = [
            0xbd, 0xe7, 0xa5, 0xf3, 0x40, 0x73, 0xb9, 0x5a, 0x2e, 0x6d, 0x63, 0x20, 0x0a, 0xd5, 0x92,
            0x9b, 0xa2, 0x3d, 0x00, 0x44, 0xb4, 0xc5, 0xfd, 0x62, 0x1d, 0x5e, 0x33, 0x2f, 0xe4, 0x61,
            0x42, 0x31, 0x5b, 0x10, 0x53, 0x13, 0x4d, 0xcb, 0xd1, 0x1b, 0x2a, 0xf6, 0xcd, 0x0e, 0xdb,
            0x9a, 0xd3, 0x1e, 0x35, 0xdb, 0x0b, 0xcf, 0x58, 0x90, 0x4f, 0xd7, 0x69, 0x38, 0xed, 0x30,
            0x51, 0x0f, 0xaa, 0x03
        ]
        let mutable k = &PrivateKey { seed_field: seed }
        precompute_private_key(k)
        let (pub, err) = new_public_key(k.public_key())
        if err != nil {
            return err
        }
        let sig = sign_without_self_test(k, msg)
        if not bytes::equal(sig, want) {
            return errors::new("unexpected result")
        }
        return verify_without_self_test(pub, msg, sig)
    })
})
