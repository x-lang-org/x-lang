// Copyright 2013 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/crypto/des/example_test.go
module des_test

import crypto.des

export function example_new_triple_des_cipher() {
    let ede2_key = "example key 1234" as [byte]
    let mutable triple_des_key: [byte] = nil
    triple_des_key = triple_des_key.extend(ede2_key[..<16])
    triple_des_key = triple_des_key.extend(ede2_key[..<8])
    let (_, err) = des::new_triple_des_cipher(triple_des_key)
    if err != nil {
        panic(err)
    }
}
