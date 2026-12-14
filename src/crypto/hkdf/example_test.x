// Copyright 2014 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/crypto/hkdf/example_test.go
module hkdf_test

import bytes
import crypto.hkdf
import crypto.rand
import crypto.sha256
import fmt
import strconv

// Usage example that expands one master secret into three other
// cryptographically secure keys.
export function example_usage() {
    let hash = sha256::new
    let key_len = hash().size() / 2
    let secret: [byte] = [0x00, 0x01, 0x02, 0x03]
    let salt = ([byte])::with_length(hash().size())
    {
        let (_, err) = rand::read(salt)
        if err != nil {
            panic(err)
        }
    }
    let info = "hkdf example"
    let mutable keys: [[byte]] = nil
    for i in 0..<3 {
        let (key, err) = hkdf::key(hash, secret, salt, info + strconv::itoa(i), key_len)
        if err != nil {
            panic(err)
        }
        keys = keys.appending(key)
    }
    for i in 0..<keys.length() {
        fmt::printf("Key #%d: %v\n", i + 1, not bytes::equal(keys[i], ([byte])::with_length(16)))
    }
}
