// Copyright 2021 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/crypto/ed25519/ed25519vectors_test.go
module ed25519_test

import crypto.ed25519
import crypto.internal.cryptotest
import encoding.hex
import encoding.json
import os
import path.filepath
import testing

// test_ed25519_vectors runs a very large set of test vectors that exercise all
// combinations of low-order points, low-order components, and non-canonical
// encodings. These vectors lock in unspecified and spec-divergent behaviors in
// edge cases that are not security relevant in most contexts, but that can
// cause issues in consensus applications if changed.
// Our behavior matches the "classic" unwritten verification rules of the
// "ref10" reference implementation.
// Note that although we test for these edge cases, they are not covered by the
// Go 1 Compatibility Promise. Applications that need stable verification rules
// should use github.com/hdevalence/ed25519consensus.
// See https://hdevalence.ca/blog/2020-10-04-its-25519am for more details.
export function test_ed25519_vectors(mutable t: &testing::T) {
    let json_vectors = download_ed25519_vectors(t)
    let mutable vectors: [struct { export a: string, export r: string, export s: string, export m: string, export flags: [string] }] = nil
    {
        let err = json::unmarshal(json_vectors, &vectors)
        if err != nil {
            t.common.fatal(err)
        }
    }
    for (i, v) in vectors {
        let mutable expected_to_verify = true
        for f in v.flags {
            when f is {
                "LowOrderResidue" => {
                    expected_to_verify = false
                }
                "NonCanonicalR" => {
                    expected_to_verify = false
                }
            }
        }
        let public_key = decode_hex(t, v.a)
        let signature = decode_hex(t, v.r).extend(decode_hex(t, v.s))
        let message = v.m as [byte]
        let did_verify = ed25519::verify(public_key, message, signature)
        if did_verify and not expected_to_verify {
            t.common.errorf("#%d: vector with flags %s unexpectedly verified", i, v.flags)
        }
        if not did_verify and expected_to_verify {
            t.common.errorf("#%d: vector with flags %s unexpectedly rejected", i, v.flags)
        }
    }
}

function download_ed25519_vectors(mutable t: &testing::T) -> [byte] {
    let path = "filippo.io/mostly-harmless/ed25519vectors"
    let version = "v0.0.0-20210322192420-30a2d7243a94"
    let dir = cryptotest::fetch_module(t, path, version)
    let (json_vectors, err) = os::read_file(filepath::join(dir, "ed25519vectors.json"))
    if err != nil {
        t.common.fatalf("failed to read ed25519vectors.json: %v", err)
    }
    return json_vectors
}

function decode_hex(mutable t: &testing::T, s: string) -> [byte] {
    t.common.helper()
    let (b, err) = hex::decode_string(s)
    if err != nil {
        t.common.errorf("invalid hex: %v", err)
    }
    return b
}
