// Copyright 2009 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// 
// Package hmac implements the Keyed-Hash Message Authentication Code (HMAC) as
// defined in U.S. Federal Information Processing Standards Publication 198.
// An HMAC is a cryptographic hash that uses a key to sign a message.
// The receiver verifies the hash by recomputing it using the same key.
// 
// Receivers should be careful to use Equal to compare MACs in order to avoid
// timing side-channels:
// 
// // ValidMAC reports whether messageMAC is a valid HMAC tag for message.
// func ValidMAC(message, messageMAC, key []byte) bool {
// mac := hmac.New(sha256.New, key)
// mac.Write(message)
// expectedMAC := mac.Sum(nil)
// return hmac.Equal(messageMAC, expectedMAC)
// }
// 

// Translated from go1.27.5 src/crypto/hmac/hmac.go
module hmac

import crypto.internal.boring
import crypto.internal.fips140.hmac
import crypto.internal.fips140hash
import crypto.internal.fips140only
import crypto.subtle
import hash

// new returns a new HMAC hash using the given `hash::Hash` type and key.
// New functions like [crypto/sha256.New] can be used as h.
// h must return a new Hash every time it is called.
// Note that unlike other hash implementations in the standard library,
// the returned Hash does not implement [encoding.BinaryMarshaler]
// or [encoding.BinaryUnmarshaler].
export function new(mutable h: () -> hash::Hash, key: [byte]) -> hash::Hash {
    if boring::ENABLED {
        let hm = boring::new_hmac(h, key)
        if hm != nil {
            return hm
        }
    }
    h = fips140hash::unwrap_new(h)
    if fips140only::enforced() {
        if key.length() < 112 / 8 {
            panic("crypto/hmac: use of keys shorter than 112 bits is not allowed in FIPS 140-only mode")
        }
        if not fips140only::approved_hash(h()) {
            panic("crypto/hmac: use of hash functions other than SHA-2 or SHA-3 is not allowed in FIPS 140-only mode")
        }
    }
    return hmac::new(h, key)
}

// equal compares two MACs for equality without leaking timing information.
export function equal(mac1: [byte], mac2: [byte]) -> boolean {
    return subtle::constant_time_compare(mac1, mac2) == 1
}
