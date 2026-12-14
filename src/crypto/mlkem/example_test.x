// Copyright 2024 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/crypto/mlkem/example_test.go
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
    let mutable shared_secret: [byte] = nil
    (shared_secret, err) = dk.decapsulate(ciphertext)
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
    let mutable shared_secret: [byte] = nil
    (shared_secret, ciphertext) = ek.encapsulate()
    _ = shared_secret
    return ciphertext
}
