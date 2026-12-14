// Copyright 2026 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// Package wycheproof provides helper utilities for writing tests that
// rely on Wycheproof test vector schemas and JSON vector data.
// See https://github.com/C2SP/wycheproof for more information.

// Translated from go1.27.5 src/crypto/internal/cryptotest/wycheproof/wycheproof.go
module wycheproof

import crypto
import crypto.internal.cryptotest
import encoding.hex
import encoding.json
import flag
import fmt
import internal.testenv
import os
import path
import reflect
import testing

// wycheproofDir, if set, points to a local Wycheproof checkout that
// LoadVectorFile should read test vectors from.
let wycheproof_dir = flag::string("wycheproof-dir", "", "path to a local Wycheproof checkout to load test vectors from.")

// load_vector_file unmarshals Wycheproof JSON test vector file by name.
// Typically, the value argument will be a pointer to a Wycheproof schema
// type representing the in-memory structure of the JSON data.
// Panics if there is an error reading the Wycheproof JSON vector data file,
// or if it can't be unmarshalled into the provided value.
export function load_vector_file(mutable t: &testing::T, filename: string, value: any) {
    testenv::skip_if_short_and_slow(t)
    let mutable dir = *wycheproof_dir
    if dir == "" {
        dir = cryptotest::fetch_module(t, "github.com/c2sp/wycheproof", WYCHEPROOF_VERSION)
    }
    let (content, mutable err) = os::read_file(path::join(dir, "testvectors_v1", filename))
    if err != nil {
        t.common.fatalf("missing Wycheproof vector file %q: %v", filename, err)
    }
    err = json::unmarshal(content, value)
    if err != nil {
        t.common.fatalf("failed to unmarshal vector file %q: %v", filename, err)
    }
}

// should_pass returns true if a test should pass informed by expected result
// and flags.
// flagsShouldPass is a map used to determine if an "acceptable" result test
// case should pass based on test's flags.
// Every possible flag value that's associated with an "acceptable" result
// should be explicitly specified, otherwise ShouldPass will panic.
export function should_pass(mutable t: &testing::T, result: Result, flags: [string], flags_should_pass: {string: boolean}) -> boolean {
    when result is {
        "valid" => {
            return true
        }
        "invalid" => {
            return false
        }
        "acceptable" => {
            for flag in flags {
                let (pass, ok) = flags_should_pass[flag]
                if not ok {
                    t.common.fatalf("unspecified flag: %q", flag)
                }
                if not pass {
                    return false
                }
            }
            return true
        }
        _ => {
            t.common.fatalf("unexpected result: %v", result)
            return false
        }
    }
}

// parse_hash maps from a Wycheproof hash name to a crypto.Hash implementation
// It panics if the provided hash name is unknown.
export function parse_hash(h: string) -> crypto::Hash {
    when h is {
        "SHA-1" => {
            return crypto::SHA1
        }
        "SHA-256" => {
            return crypto::SHA256
        }
        "SHA-224" => {
            return crypto::SHA224
        }
        "SHA-384" => {
            return crypto::SHA384
        }
        "SHA-512" => {
            return crypto::SHA512
        }
        "SHA-512/224" => {
            return crypto::SHA512_224
        }
        "SHA-512/256" => {
            return crypto::SHA512_256
        }
        "SHA3-224" => {
            return crypto::SHA3_224
        }
        "SHA3-256" => {
            return crypto::SHA3_256
        }
        "SHA3-384" => {
            return crypto::SHA3_384
        }
        "SHA3-512" => {
            return crypto::SHA3_512
        }
        _ => {
            panic(fmt::sprintf("unknown hash algorithm: %q", h))
        }
    }
}

// test_name returns a t.Run subtest name for a Wycheproof test vector.
export function test_name(file: string, tv: any) -> string {
    let mutable v = reflect::value_of(tv)
    if v.kind() == reflect::POINTER {
        v = v.elem()
    }
    let tc_id = v.field_by_name("TcId").int()
    let comment = v.field_by_name("Comment").string()
    let mutable name = fmt::sprintf("%s #%d", file, tc_id)
    if comment != "" {
        name += " " + comment
    }
    return name
}

// must_decode_hex is a helper that decodes the provided string or panics.
// Many Wycheproof vector values are hex encoded strings and in a test context
// we don't intend to handle decoding errors gracefully.
export function must_decode_hex(h: string) -> [byte] {
    let (d, err) = hex::decode_string(h)
    if err != nil {
        panic(err)
    }
    return d
}

// must_panic calls fn and fails the test if fn does not panic.
// This is useful for testing that invalid inputs (like incorrect nonce sizes
// for AEAD ciphers) properly trigger panics rather than silently accepting
// the bad input.
export function must_panic(mutable t: &testing::T, name: string, fn: () -> unit) {
    t.common.helper()
    defer function() {
        {
            let r = recover()
            if r == nil {
                t.common.errorf("%s: expected panic but didn't get one", name)
            }
        }
    }()
    fn()
}
