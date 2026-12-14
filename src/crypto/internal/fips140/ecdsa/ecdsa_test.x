// Copyright 2024 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/crypto/internal/fips140/ecdsa/ecdsa_test.go
module ecdsa

import bytes
import crypto.internal.fips140.bigmod
import crypto.rand
import io
import testing
import unsafe as _

//go:linkname test_random_point crypto/internal/fips140/ecdsa.TestRandomPoint
export function test_random_point(mutable t: &testing::T) {
    t.run("P-224", function(t: &testing::T) {
        test_random_point_inner(t, p224())
    })
    t.run("P-256", function(t: &testing::T) {
        test_random_point_inner(t, p256())
    })
    t.run("P-384", function(t: &testing::T) {
        test_random_point_inner(t, p384())
    })
    t.run("P-521", function(t: &testing::T) {
        test_random_point_inner(t, p521())
    })
}

function test_random_point_inner<P: Point<P>>(mutable t: &testing::T, c: &Curve<P>) {
    t.cleanup(function() {
        testing_only_rejection_sampling_looped = nil
    })
    let mutable loop_count: integer = 0
    testing_only_rejection_sampling_looped = function() {
        loop_count += 1
    }
    let mutable r = io::multi_reader(bytes::new_reader(bytes::repeat([0xff], 100)), rand::reader)
    {
        let (mutable k, p, err) = random_point(c, function(b: [byte]) -> Error {
            let (_, err) = r.read(b)
            return err
        })
        if err != nil {
            t.fatal(err)
        } else if k.is_zero() == 1 {
            t.error("k is zero")
        } else if p.bytes()[0] != 4 {
            t.error("p is infinity")
        }
    }
    if loop_count == 0 {
        t.error("overflow was not rejected")
    }
    loop_count = 0
    r = io::multi_reader(bytes::new_reader(bytes::repeat([0], 100)), rand::reader)
    {
        let (mutable k, p, err) = random_point(c, function(b: [byte]) -> Error {
            let (_, err) = r.read(b)
            return err
        })
        if err != nil {
            t.fatal(err)
        } else if k.is_zero() == 1 {
            t.error("k is zero")
        } else if p.bytes()[0] != 4 {
            t.error("p is infinity")
        }
    }
    if loop_count == 0 {
        t.error("zero was not rejected")
    }
    loop_count = 0
    if c.curve == P256 {
        return
    }
    {
        let (mutable k, p, err) = random_point(c, function(b: [byte]) -> Error {
            let (_, err) = rand::reader.read(b)
            return err
        })
        if err != nil {
            t.fatal(err)
        } else if k.is_zero() == 1 {
            t.error("k is zero")
        } else if p.bytes()[0] != 4 {
            t.error("p is infinity")
        }
    }
    if loop_count > 0 {
        t.error("unexpected rejection")
    }
}

//go:linkname test_hash_to_nat crypto/internal/fips140/ecdsa.TestHashToNat
export function test_hash_to_nat(mutable t: &testing::T) {
    t.run("P-224", function(t: &testing::T) {
        test_hash_to_nat_inner(t, p224())
    })
    t.run("P-256", function(t: &testing::T) {
        test_hash_to_nat_inner(t, p256())
    })
    t.run("P-384", function(t: &testing::T) {
        test_hash_to_nat_inner(t, p384())
    })
    t.run("P-521", function(t: &testing::T) {
        test_hash_to_nat_inner(t, p521())
    })
}

function test_hash_to_nat_inner<P: Point<P>>(t: &testing::T, c: &Curve<P>) {
    {
        let mutable l = 0
        while l < 600 {
            let h = bytes::repeat([0xff], l)
            hash_to_nat(c, bigmod::new_nat(), h)
            l += 1
        }
    }
}
