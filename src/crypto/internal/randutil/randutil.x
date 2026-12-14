// Copyright 2018 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// Package randutil contains internal randomness utilities for various
// crypto packages.

// Translated from go1.27.5 src/crypto/internal/randutil/randutil.go
module randutil

import io
import math.rand.v2 as rand

// maybe_read_byte reads a single byte from r with 50% probability. This is used
// to ensure that callers do not depend on non-guaranteed behaviour, e.g.
// assuming that rsa.GenerateKey is deterministic w.r.t. a given random stream.
// This does not affect tests that pass a stream of fixed bytes as the random
// source (e.g. a zeroReader).
export function maybe_read_byte(r: io::Reader) {
    if rand::uint64_val() & 1 == 1 {
        return
    }
    let buf: [byte; 1] = ([byte; 1])::zero()
    r.read(buf[..])
}
