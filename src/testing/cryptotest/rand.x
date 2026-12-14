// Copyright 2025 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// Package cryptotest provides deterministic random source testing.

// Translated from go1.27.5 src/testing/cryptotest/rand.go
module cryptotest

import crypto.rand as cryptorand
import internal.byteorder
import io
import math.rand.v2 as mathrand
import sync
import testing
import crypto.rand as _
import unsafe as _

//go:linkname rand_set_testing_reader crypto/internal/rand.SetTestingReader
extern function rand_set_testing_reader(r: io::Reader)

//go:linkname testing_check_parallel testing.checkParallel
extern function testing_check_parallel(t: &testing::T)

//go:linkname set_global_random testing/cryptotest.SetGlobalRandom
// set_global_random sets a global, deterministic cryptographic randomness source
// for the duration of test t. It affects crypto/rand, and all implicit sources
// of cryptographic randomness in the crypto/... packages.
// SetGlobalRandom may be called multiple times in the same test to reset the
// random stream or change the seed.
// Because SetGlobalRandom affects the whole process, it cannot be used in
// parallel tests or tests with parallel ancestors.
// Note that the way cryptographic algorithms use randomness is generally not
// specified and may change over time. Thus, if a test expects a specific output
// from a cryptographic function, it may fail in the future even if it uses
// SetGlobalRandom.
// SetGlobalRandom is not supported when building against the Go Cryptographic
// Module v1.0.0 (i.e. when [crypto/fips140.Version] returns "v1.0.0").
export function set_global_random(mutable t: &testing::T, seed: uint64) {
    if t == nil {
        panic("cryptotest: SetGlobalRandom called with a nil *testing.T")
    }
    if not testing::testing() {
        panic("cryptotest: SetGlobalRandom used in a non-test binary")
    }
    testing_check_parallel(t)
    let s: [byte; 32] = ([byte; 32])::zero()
    byteorder::le_put_uint64(s[..<8], seed)
    let r = &LockedReader { r: mathrand::new_cha_cha8(s) }
    rand_set_testing_reader(r)
    let previous = cryptorand::reader
    cryptorand::reader = r
    t.cleanup(function() {
        cryptorand::reader = previous
        rand_set_testing_reader(nil)
    })
}

struct LockedReader {
    export mutex: sync::Mutex,
    r: &mathrand::ChaCha8,
}

export function (self_recv: &LockedReader).lock() {
    self_recv.mutex.lock()
}

export function (self_recv: &LockedReader).try_lock() -> boolean {
    return self_recv.mutex.try_lock()
}

export function (self_recv: &LockedReader).unlock() {
    self_recv.mutex.unlock()
}

export function (mutable lr: &LockedReader).read(b: [byte]) -> (integer, Error) {
    lr.mutex.lock()
    defer lr.mutex.unlock()
    return lr.r.read(b)
}
