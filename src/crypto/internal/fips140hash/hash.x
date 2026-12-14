// Copyright 2024 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/crypto/internal/fips140hash/hash.go
module fips140hash

import crypto.internal.fips140.sha3 as fsha3
import crypto.sha3
import hash
import unsafe as _

//go:linkname sha3_unwrap crypto/internal/fips140hash.sha3Unwrap
extern function sha3_unwrap(_: &sha3::SHA3) -> &fsha3::Digest

//go:linkname unwrap crypto/internal/fips140hash.Unwrap
// unwrap returns h, or a crypto/internal/fips140 inner implementation of h.
// The return value can be type asserted to one of
// [crypto/internal/fips140/sha256.Digest],
// [crypto/internal/fips140/sha512.Digest], or
// [crypto/internal/fips140/sha3.Digest] if it is a FIPS 140-3 approved hash.
export function unwrap(h: hash::Hash) -> hash::Hash {
    {
        let (sha3, ok) = try_as<&sha3::SHA3>(h)
        if ok {
            return sha3_unwrap(sha3)
        }
    }
    return h
}

// unwrap_new returns a function that calls newHash and applies `unwrap` to the
// return value.
export function unwrap_new<Hash: hash::Hash>(new_hash: () -> Hash) -> () -> hash::Hash {
    return function() -> hash::Hash {
        return unwrap(new_hash())
    }
}
