// Copyright 2025 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
//x:build fips140v1.0

// X 0.0.2 — src/crypto/hpke/aead_fips140v1.0.x
module hpke

import crypto.aes
import crypto.cipher

function new_aesgcm(key: [byte]) -> (cipher::AEAD, Error) {
    let (b, err) = aes::new_cipher(key)
    if err != nil {
        return (nil, err)
    }
    return cipher::new_gcm(b)
}
