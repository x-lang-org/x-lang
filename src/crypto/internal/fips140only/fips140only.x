// Copyright 2024 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/crypto/internal/fips140only/fips140only.go
module fips140only

import crypto.fips140
import crypto.internal.fips140.sha256
import crypto.internal.fips140.sha3
import crypto.internal.fips140.sha512
import hash

// enforced reports whether FIPS 140-only mode is enabled and enforced, in which non-approved
// cryptography returns an error or panics.
export function enforced() -> boolean {
    return fips140::enforced()
}

export function approved_hash(h: hash::Hash) -> boolean {
    when h is {
        &sha256::Digest | &sha512::Digest | &sha3::Digest => {
            return true
        }
        _ => {
            return false
        }
    }
}
