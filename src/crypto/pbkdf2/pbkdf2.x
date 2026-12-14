// Copyright 2012 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// Package pbkdf2 implements the key derivation function PBKDF2 as defined in
// RFC 8018 (PKCS #5 v2.1).
//
// A key derivation function is useful when encrypting data based on a password
// or any other not-fully-random data. It uses a pseudorandom function to derive
// a secure encryption key based on the password.

// Translated from go1.27.5 src/crypto/pbkdf2/pbkdf2.go
module pbkdf2

import crypto.internal.fips140.pbkdf2
import crypto.internal.fips140hash
import crypto.internal.fips140only
import errors
import hash

// key derives a key from the password, salt and iteration count, returning a
// [byte] of length keyLength that can be used as cryptographic key. The key is
// derived based on the method described as PBKDF2 with the HMAC variant using
// the supplied hash function.
// For example, to use a HMAC-SHA-1 based PBKDF2 key derivation function, you
// can get a derived key for e.g. AES-256 (which needs a 32-byte key) by
// doing:
// dk, err := pbkdf2.Key(sha1.New, "some password", salt, 4096, 32)
// Remember to get a good random salt. At least 8 bytes is recommended by the
// RFC.
// Using a higher iteration count will increase the cost of an exhaustive
// search but will also make derivation proportionally slower.
// keyLength must be a positive integer between 1 and (2^32 - 1) * h.Size().
// Setting keyLength to a value outside of this range will result in an error.
export function key<Hash: hash::Hash>(h: () -> Hash, password: string, salt: [byte], iter: integer, key_length: integer) -> ([byte], Error) {
    let fh = fips140hash::unwrap_new(h)
    if fips140only::enforced() {
        if key_length < 112 / 8 {
            return (nil, errors::new("crypto/pbkdf2: use of keys shorter than 112 bits is not allowed in FIPS 140-only mode"))
        }
        if salt.length() < 128 / 8 {
            return (nil, errors::new("crypto/pbkdf2: use of salts shorter than 128 bits is not allowed in FIPS 140-only mode"))
        }
        if not fips140only::approved_hash(fh()) {
            return (nil, errors::new("crypto/pbkdf2: use of hash functions other than SHA-2 or SHA-3 is not allowed in FIPS 140-only mode"))
        }
    }
    return pbkdf2::key(fh, password, salt, iter, key_length)
}
