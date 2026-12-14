// Copyright 2025 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/crypto/internal/cryptotest/hash.go
module cryptotest

import crypto.internal.boring
import crypto.internal.fips140
import hash
import internal.testhash
import io
import math.rand
import testing
import time

export type MakeHash = () -> hash::Hash

// test_hash performs a set of tests on hash.Hash implementations, checking the
// documented requirements of Write, Sum, Reset, Size, and BlockSize.
export function test_hash(mutable t: &testing::T, mh: MakeHash) {
    t.run("OutOfBounds", function(t: &testing::T) {
        let (mutable start, mutable end) = boundary_slices(t, 1000)
        let h = mh()
        for i in 0..<start.length() + 1 {
            h.write(start[..<i])
            h.write(start[start.length() - i..])
            h.write(end[..<i])
            h.write(end[end.length() - i..])
        }
        (start, end) = boundary_slices(t, h.size())
        h.sum(start[..<0])
        h.sum(end[..<0])
    })
    if boring::ENABLED or fips140::version() == "v1.0.0" {
        testhash::test_hash_without_clone(t, mh as testhash::MakeHash)
        return
    }
    testhash::test_hash(t, mh as testhash::MakeHash)
}

function new_rand_reader(mutable t: &testing::T) -> io::Reader {
    let seed = time::now().unix_nano()
    t.common.logf("Deterministic RNG seed: 0x%x", seed)
    return rand::new(rand::new_source(seed))
}
