// Copyright 2025 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// Package mlkemtest provides testing functions for the ML-KEM algorithm.

// Translated from go1.27.5 src/crypto/mlkem/mlkemtest/mlkemtest.go
module mlkemtest

import crypto.internal.fips140.mlkem as fips140mlkem
import crypto.internal.fips140only
import crypto.mlkem
import errors

// encapsulate768 implements derandomized ML-KEM-768 encapsulation
// (ML-KEM.Encaps_internal from FIPS 203) using the provided encapsulation key
// ek and 32 bytes of randomness.
// It must only be used for known-answer tests.
export function encapsulate768(mutable ek: &mlkem::EncapsulationKey768, random: [byte]) -> ([byte], [byte], Error) {
    let mutable shared_key: [byte] = nil
    let mutable ciphertext: [byte] = nil
    let mutable err: Error = nil
    if random.length() != 32 {
        return (nil, nil, errors::new("mlkemtest: Encapsulate768: random must be 32 bytes"))
    }
    if fips140only::enforced() {
        return (nil, nil, errors::new("crypto/mlkem/mlkemtest: use of derandomized encapsulation is not allowed in FIPS 140-only mode"))
    }
    let mutable k: &fips140mlkem::EncapsulationKey768 = nil
    (k, err) = fips140mlkem::new_encapsulation_key768(ek.bytes())
    if err != nil {
        return (nil, nil, errors::new("mlkemtest: Encapsulate768: failed to reconstruct key: " + err.error()))
    }
    (shared_key, ciphertext) = k.encapsulate_internal(random as &[byte; 32])
    return (shared_key, ciphertext, nil)
}

// encapsulate1024 implements derandomized ML-KEM-1024 encapsulation
// (ML-KEM.Encaps_internal from FIPS 203) using the provided encapsulation key
// ek and 32 bytes of randomness.
// It must only be used for known-answer tests.
export function encapsulate1024(mutable ek: &mlkem::EncapsulationKey1024, random: [byte]) -> ([byte], [byte], Error) {
    let mutable shared_key: [byte] = nil
    let mutable ciphertext: [byte] = nil
    let mutable err: Error = nil
    if random.length() != 32 {
        return (nil, nil, errors::new("mlkemtest: Encapsulate1024: random must be 32 bytes"))
    }
    if fips140only::enforced() {
        return (nil, nil, errors::new("crypto/mlkem/mlkemtest: use of derandomized encapsulation is not allowed in FIPS 140-only mode"))
    }
    let mutable k: &fips140mlkem::EncapsulationKey1024 = nil
    (k, err) = fips140mlkem::new_encapsulation_key1024(ek.bytes())
    if err != nil {
        return (nil, nil, errors::new("mlkemtest: Encapsulate1024: failed to reconstruct key: " + err.error()))
    }
    (shared_key, ciphertext) = k.encapsulate_internal(random as &[byte; 32])
    return (shared_key, ciphertext, nil)
}
