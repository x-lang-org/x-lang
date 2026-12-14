// Copyright 2025 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
//go:build !fips140v1.0

// Translated from go1.27.5 src/crypto/hpke/aead_fips140v1.26.go
module hpke

import crypto.cipher
import crypto.internal.fips140.aes
import crypto.internal.fips140.aes.gcm

function new_aesgcm(key: [byte]) -> (cipher::AEAD, Error) {
    let (b, err) = aes::new(key)
    if err != nil {
        return (nil, err)
    }
    return gcm::new_gcm_for_hpke(b)
}
