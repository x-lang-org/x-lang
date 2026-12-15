// Copyright 2024 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// Package drbg provides cryptographically secure random bytes
// usable by FIPS code. In FIPS mode it uses an SP 800-90A Rev. 1
// Deterministic Random Bit Generator (DRBG). Otherwise,
// it uses the operating system's random number generator.

// X 0.0.1 — src/crypto/internal/fips140/drbg/rand.x
module drbg

import crypto.internal.fips140
import crypto.internal.sysrand
import io
import sync
import sync.atomic

// getEntropy is very slow (~500µs), so we don't want it on the hot path.
// We keep both a persistent DRBG instance and a pool of additional instances.
// Occasional uses will use drbgInstance, even if the pool was emptied since the
// last use. Frequent concurrent uses will fill the pool and use it.
let mutable drbg_instance: atomic::Pointer<Counter>

let mutable drbg_pool = sync::Pool { new: function() -> any {
    return new_counter(get_entropy())
} }

// read fills b with cryptographically secure random bytes. In FIPS mode, it
// uses an SP 800-90A Rev. 1 Deterministic Random Bit Generator (DRBG).
// Otherwise, it uses the operating system's random number generator.
export function read(mutable b: [byte]) {
    if testing_reader != nil {
        fips140::record_non_approved()
        let bb = ([byte])::with_length(b.length())
        testing_reader.read(bb)
        b.copy_from(bb)
        return
    }
    if not fips140::enabled {
        sysrand::read(b)
        return
    }
    let mutable additional_input = &([byte; SEED_SIZE])::zero()
    sysrand::read(additional_input[..<16])
    let mutable drbg = drbg_instance.swap(nil)
    if drbg == nil {
        drbg = assert_as<&Counter>(drbg_pool.get())
    }
    defer function() {
        if not drbg_instance.compare_and_swap(nil, drbg) {
            drbg_pool.put(drbg)
        }
    }()
    while b.length() > 0 {
        let size = min(b.length(), MAX_REQUEST_SIZE)
        {
            let reseed_required = drbg.generate(b[..<size], additional_input)
            if reseed_required {
                drbg.reseed(get_entropy(), additional_input)
                additional_input = nil
                continue
            }
        }
        b = b[size..]
    }
}

let mutable testing_reader: io::Reader

// set_testing_reader sets a global, deterministic cryptographic randomness source
// for testing purposes. Its Read method must never return an error, it must
// never return short, and it must be safe for concurrent use.
// This is only intended to be used by the testing/cryptotest package.
export function set_testing_reader(r: io::Reader) {
    testing_reader = r
}

// DefaultReader is a sentinel type, embedded in the default
// [crypto/rand.Reader], used to recognize it when passed to
// APIs that accept a rand io.Reader.
// Any `io::Reader` that embeds this type is assumed to
// call `read` as its [io.Reader.Read] method.
export struct DefaultReader {}

function (d: DefaultReader).default_reader() {
}

let mutable registered_default_reader: io::Reader = nil

export function set_default_reader(r: io::Reader) {
    registered_default_reader = r
}

// is_default_reader reports whether the r embeds the `DefaultReader` type.
export function is_default_reader(r: io::Reader) -> boolean {
    if r != nil and r == registered_default_reader {
        return true
    }
    let (_, ok) = try_as<interface { private function default_reader() }>(r)
    return ok
}

// read_with_reader uses Reader to fill b with cryptographically secure random
// bytes. It is intended for use in APIs that expose a rand io.Reader.
export function read_with_reader(r: io::Reader, b: [byte]) -> Error {
    if is_default_reader(r) {
        read(b)
        return nil
    }
    fips140::record_non_approved()
    let (_, err) = io::read_full(r, b)
    return err
}
