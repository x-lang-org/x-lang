// Copyright 2024 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.2 — src/crypto/mlkem/example_test.x
module mlkem_test

import crypto.mlkem
import log

export function example() {
    let (mutable dk, mutable err) = mlkem::generate_key768()
    if err != nil {
        log::fatal(err)
    }
    let encapsulation_key = dk.encapsulation_key().bytes()
    let ciphertext = bob(encapsulation_key)
    let (shared_secret, _re_0_1) = dk.decapsulate(ciphertext)
    err = _re_0_1
    if err != nil {
        log::fatal(err)
    }
    _ = shared_secret
}

export function bob(encapsulation_key: [byte]) -> [byte] {
    let mutable ciphertext: [byte] = nil
    let (mutable ek, err) = mlkem::new_encapsulation_key768(encapsulation_key)
    if err != nil {
        log::fatal(err)
    }
    let (shared_secret, _re_1_1) = ek.encapsulate()
    ciphertext = _re_1_1
    _ = shared_secret
    return ciphertext
}
