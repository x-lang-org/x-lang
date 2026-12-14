// Copyright 2024 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/crypto/internal/fips140/rsa/pkcs1v15_test.go
module rsa

import bytes
import crypto
import crypto.x509.pkix
import encoding.asn1
import testing

export function test_hash_prefixes(mutable t: &testing::T) {
    let prefixes = {
        crypto::MD5: [1, 2, 840, 113549, 2, 5],
        crypto::SHA1: [1, 3, 14, 3, 2, 26],
        crypto::SHA224: [2, 16, 840, 1, 101, 3, 4, 2, 4],
        crypto::SHA256: [2, 16, 840, 1, 101, 3, 4, 2, 1],
        crypto::SHA384: [2, 16, 840, 1, 101, 3, 4, 2, 2],
        crypto::SHA512: [2, 16, 840, 1, 101, 3, 4, 2, 3],
        crypto::SHA512_224: [2, 16, 840, 1, 101, 3, 4, 2, 5],
        crypto::SHA512_256: [2, 16, 840, 1, 101, 3, 4, 2, 6],
        crypto::SHA3_224: [2, 16, 840, 1, 101, 3, 4, 2, 7],
        crypto::SHA3_256: [2, 16, 840, 1, 101, 3, 4, 2, 8],
        crypto::SHA3_384: [2, 16, 840, 1, 101, 3, 4, 2, 9],
        crypto::SHA3_512: [2, 16, 840, 1, 101, 3, 4, 2, 10],
    }
    for (h, oid) in prefixes {
        let (mutable want, err) = asn1::marshal(struct { export hash_algorithm: pkix::AlgorithmIdentifier, export hash: [byte] } { hash_algorithm: pkix::AlgorithmIdentifier { algorithm: oid, parameters: asn1::null_raw_value }, hash: ([byte])::with_length(h.size()) })
        if err != nil {
            t.common.fatal(err)
        }
        want = want[..<want.length() - h.size()]
        let got = hash_prefixes[h.string()]
        if not bytes::equal(got, want) {
            t.common.errorf("%s: got %x, want %x", h, got, want)
        }
    }
}
