// Copyright 2024 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// Package hash implements hash functions used in the compiler toolchain.

// Translated from go1.27.5 src/cmd/internal/hash/hash.go
module hash

import crypto.sha256
import hash

// SIZE32 is the size of the 32-byte hash functions `new32` and `sum32`.
export const SIZE32 = 32

// new32 returns a new `hash::Hash` computing the 32-byte hash checksum.
// Note that New32 and `sum32` compute different hashes.
export function new32() -> hash::Hash {
    let h = sha256::new()
    (_, _) = h.write([1])
    return h
}

// sum32 returns a 32-byte checksum of the data.
// Note that Sum32 and `new32` compute different hashes.
export function sum32(data: [byte]) -> [byte; 32] {
    let mutable sum = sha256::sum256(data)
    sum[0] ^= 0xff
    return sum
}
