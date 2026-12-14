// Copyright 2011 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/crypto/rand/example_test.go
module rand_test

import crypto.rand
import fmt
import math.big

// example_int prints a single cryptographically secure pseudorandom number between 0 and 99 inclusive.
export function example_int() {
    let (mutable a, _) = rand::int_val(rand::reader, big::new_int(100))
    fmt::println(a.int64())
}

// example_prime prints a cryptographically secure pseudorandom 64 bit prime number.
export function example_prime() {
    let (mutable a, _) = rand::prime(rand::reader, 64)
    fmt::println(a.int64())
}

// example_read prints a cryptographically secure pseudorandom 32 byte key.
export function example_read() {
    let key = ([byte])::with_length(32)
    rand::read(key)
    fmt::printf("% x\n", key)
}

// example_text prints a random key encoded in base32.
export function example_text() {
    let key = rand::text()
    fmt::println(key)
}
