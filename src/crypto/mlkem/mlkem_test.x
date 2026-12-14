// Copyright 2023 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/crypto/mlkem/mlkem_test.go
module mlkem_test

import bytes
import crypto.internal.fips140.mlkem
import crypto.internal.fips140.sha3
import crypto.mlkem as .
import crypto.mlkem.mlkemtest
import crypto.rand
import encoding.hex
import flag
import testing

interface EncapsulationKey {
    function bytes() -> [byte]
    function encapsulate() -> ([byte], [byte])
}

interface DecapsulationKey<E: EncapsulationKey> {
    function bytes() -> [byte]
    function decapsulate(_: [byte]) -> ([byte], Error)
    function encapsulation_key() -> E
}

export function test_round_trip(mutable t: &testing::T) {
    t.run("768", function(t: &testing::T) {
        test_round_trip_inner(t, generate_key768, new_encapsulation_key768, new_decapsulation_key768)
    })
    t.run("1024", function(t: &testing::T) {
        test_round_trip_inner(t, generate_key1024, new_encapsulation_key1024, new_decapsulation_key1024)
    })
}

function test_round_trip_inner<E: EncapsulationKey, D: DecapsulationKey<E>>(mutable t: &testing::T, generate_key: () -> (D, Error), new_encapsulation_key: ([byte]) -> (E, Error), new_decapsulation_key: ([byte]) -> (D, Error)) {
    let (dk, mutable err) = generate_key()
    if err != nil {
        t.common.fatal(err)
    }
    let ek = dk.encapsulation_key()
    let (ke, c) = ek.encapsulate()
    let mutable kd: [byte] = nil
    (kd, err) = dk.decapsulate(c)
    if err != nil {
        t.common.fatal(err)
    }
    if not bytes::equal(ke, kd) {
        t.common.fail()
    }
    let mutable ek1: E = E::zero()
    (ek1, err) = new_encapsulation_key(ek.bytes())
    if err != nil {
        t.common.fatal(err)
    }
    if not bytes::equal(ek.bytes(), ek1.bytes()) {
        t.common.fail()
    }
    let mutable dk1: D = D::zero()
    (dk1, err) = new_decapsulation_key(dk.bytes())
    if err != nil {
        t.common.fatal(err)
    }
    if not bytes::equal(dk.bytes(), dk1.bytes()) {
        t.common.fail()
    }
    let (ke1, c1) = ek1.encapsulate()
    let mutable kd1: [byte] = nil
    (kd1, err) = dk1.decapsulate(c1)
    if err != nil {
        t.common.fatal(err)
    }
    if not bytes::equal(ke1, kd1) {
        t.common.fail()
    }
    let mutable dk2: D = D::zero()
    (dk2, err) = generate_key()
    if err != nil {
        t.common.fatal(err)
    }
    if bytes::equal(dk.encapsulation_key().bytes(), dk2.encapsulation_key().bytes()) {
        t.common.fail()
    }
    if bytes::equal(dk.bytes(), dk2.bytes()) {
        t.common.fail()
    }
    let (ke2, c2) = dk.encapsulation_key().encapsulate()
    if bytes::equal(c, c2) {
        t.common.fail()
    }
    if bytes::equal(ke, ke2) {
        t.common.fail()
    }
}

export function test_bad_lengths(mutable t: &testing::T) {
    t.run("768", function(t: &testing::T) {
        test_bad_lengths_inner(t, generate_key768, new_encapsulation_key768, new_decapsulation_key768)
    })
    t.run("1024", function(t: &testing::T) {
        test_bad_lengths_inner(t, generate_key1024, new_encapsulation_key1024, new_decapsulation_key1024)
    })
}

function test_bad_lengths_inner<E: EncapsulationKey, D: DecapsulationKey<E>>(mutable t: &testing::T, generate_key: () -> (D, Error), new_encapsulation_key: ([byte]) -> (E, Error), new_decapsulation_key: ([byte]) -> (D, Error)) {
    let (dk, err) = generate_key()
    let dk_bytes = dk.bytes()
    if err != nil {
        t.common.fatal(err)
    }
    let ek = dk.encapsulation_key()
    let ek_bytes = dk.encapsulation_key().bytes()
    let (_, c) = ek.encapsulate()
    {
        let mutable i = 0
        while i < dk_bytes.length() - 1 {
            {
                let (_, err) = new_decapsulation_key(dk_bytes[..<i])
                if err == nil {
                    t.common.errorf("expected error for dk length %d", i)
                }
            }
            i += 1
        }
    }
    let mutable dk_long = dk_bytes
    {
        let mutable i = 0
        while i < 100 {
            dk_long = dk_long.appending(0)
            {
                let (_, err) = new_decapsulation_key(dk_long)
                if err == nil {
                    t.common.errorf("expected error for dk length %d", dk_long.length())
                }
            }
            i += 1
        }
    }
    {
        let mutable i = 0
        while i < ek_bytes.length() - 1 {
            {
                let (_, err) = new_encapsulation_key(ek_bytes[..<i])
                if err == nil {
                    t.common.errorf("expected error for ek length %d", i)
                }
            }
            i += 1
        }
    }
    let mutable ek_long = ek_bytes
    {
        let mutable i = 0
        while i < 100 {
            ek_long = ek_long.appending(0)
            {
                let (_, err) = new_encapsulation_key(ek_long)
                if err == nil {
                    t.common.errorf("expected error for ek length %d", ek_long.length())
                }
            }
            i += 1
        }
    }
    {
        let mutable i = 0
        while i < c.length() - 1 {
            {
                let (_, err) = dk.decapsulate(c[..<i])
                if err == nil {
                    t.common.errorf("expected error for c length %d", i)
                }
            }
            i += 1
        }
    }
    let mutable c_long = c
    {
        let mutable i = 0
        while i < 100 {
            c_long = c_long.appending(0)
            {
                let (_, err) = dk.decapsulate(c_long)
                if err == nil {
                    t.common.errorf("expected error for c length %d", c_long.length())
                }
            }
            i += 1
        }
    }
}

let million_flag = flag::bool("million", false, "run the million vector test")

// test_accumulated accumulates 10k (or 100, or 1M) random vectors and checks the
// hash of the result, to avoid checking in 150MB of test vectors.
export function test_accumulated(mutable t: &testing::T) {
    let mutable n = 10000
    let mutable expected = "8a518cc63da366322a8e7a818c7a0d63483cb3528d34a4cf42f35d5ad73f22fc"
    if testing::short() {
        n = 100
        expected = "1114b1b6699ed191734fa339376afa7e285c9e6acf6ff0177d346696ce564415"
    }
    if *million_flag {
        n = 1000000
        expected = "424bf8f0e8ae99b78d788a6e2e8e9cdaf9773fc0c08a6f433507cb559edfd0f0"
    }
    let mutable s = sha3::new_shake128()
    let mutable o = sha3::new_shake128()
    let seed = ([byte])::with_length(SEED_SIZE)
    let msg = ([byte])::with_length(32)
    let ct1 = ([byte])::with_length(CIPHERTEXT_SIZE768)
    {
        let mutable i = 0
        while i < n {
            s.read(seed)
            let (mutable dk, mutable err) = new_decapsulation_key768(seed)
            if err != nil {
                t.common.fatal(err)
            }
            let mutable ek = dk.encapsulation_key()
            o.write(ek.bytes())
            s.read(msg)
            let mutable k: [byte] = nil
            let mutable ct: [byte] = nil
            (k, ct, err) = mlkemtest::encapsulate768(ek, msg)
            if err != nil {
                t.common.fatal(err)
            }
            o.write(ct)
            o.write(k)
            let mutable kk: [byte] = nil
            (kk, err) = dk.decapsulate(ct)
            if err != nil {
                t.common.fatal(err)
            }
            if not bytes::equal(kk, k) {
                t.common.errorf("k: got %x, expected %x", kk, k)
            }
            s.read(ct1)
            let mutable k1: [byte] = nil
            (k1, err) = dk.decapsulate(ct1)
            if err != nil {
                t.common.fatal(err)
            }
            o.write(k1)
            i += 1
        }
    }
    let got = hex::encode_to_string(o.sum(nil))
    if got != expected {
        t.common.errorf("got %s, expected %s", got, expected)
    }
}

let mutable sink: byte = 0

export function benchmark_key_gen(mutable b: &testing::B) {
    let mutable d: [byte; 32] = ([byte; 32])::zero()
    let mutable z: [byte; 32] = ([byte; 32])::zero()
    rand::read(d[..])
    rand::read(z[..])
    b.reset_timer()
    {
        let mutable i = 0
        while i < b.n {
            let mutable dk = mlkem::generate_key_internal768(&d, &z)
            sink ^= dk.encapsulation_key().bytes()[0]
            i += 1
        }
    }
}

export function benchmark_encaps(mutable b: &testing::B) {
    let seed = ([byte])::with_length(SEED_SIZE)
    rand::read(seed)
    let (mutable dk, err) = new_decapsulation_key768(seed)
    if err != nil {
        b.common.fatal(err)
    }
    let ek_bytes = dk.encapsulation_key().bytes()
    b.reset_timer()
    {
        let mutable i = 0
        while i < b.n {
            let (mutable ek, err) = new_encapsulation_key768(ek_bytes)
            if err != nil {
                b.common.fatal(err)
            }
            let (k, c) = ek.encapsulate()
            sink ^= c[0] ^ k[0]
            i += 1
        }
    }
}

export function benchmark_decaps(mutable b: &testing::B) {
    let (mutable dk, err) = generate_key768()
    if err != nil {
        b.common.fatal(err)
    }
    let mutable ek = dk.encapsulation_key()
    let (_, c) = ek.encapsulate()
    b.reset_timer()
    {
        let mutable i = 0
        while i < b.n {
            let (k, _) = dk.decapsulate(c)
            sink ^= k[0]
            i += 1
        }
    }
}

export function benchmark_round_trip(mutable b: &testing::B) {
    let (mutable dk, err) = generate_key768()
    if err != nil {
        b.common.fatal(err)
    }
    let mutable ek = dk.encapsulation_key()
    let ek_bytes = ek.bytes()
    let (_, c) = ek.encapsulate()
    b.run("Alice", function(mutable b: &testing::B) {
        {
            let mutable i = 0
            while i < b.n {
                let (mutable dk_s, mutable err) = generate_key768()
                if err != nil {
                    b.common.fatal(err)
                }
                let ek_s = dk_s.encapsulation_key().bytes()
                sink ^= ek_s[0]
                let mutable ks: [byte] = nil
                (ks, err) = dk.decapsulate(c)
                if err != nil {
                    b.common.fatal(err)
                }
                sink ^= ks[0]
                i += 1
            }
        }
    })
    b.run("Bob", function(mutable b: &testing::B) {
        {
            let mutable i = 0
            while i < b.n {
                let (mutable ek, err) = new_encapsulation_key768(ek_bytes)
                if err != nil {
                    b.common.fatal(err)
                }
                let (ks, c_s) = ek.encapsulate()
                sink ^= c_s[0] ^ ks[0]
                i += 1
            }
        }
    })
}

// Test that the constants from the public API match the corresponding values from the internal API.
export function test_constant_sizes(mutable t: &testing::T) {
    if SHARED_KEY_SIZE != mlkem::SHARED_KEY_SIZE {
        t.common.errorf("SharedKeySize mismatch: got %d, want %d", SHARED_KEY_SIZE, mlkem::SHARED_KEY_SIZE)
    }
    if SEED_SIZE != mlkem::SEED_SIZE {
        t.common.errorf("SeedSize mismatch: got %d, want %d", SEED_SIZE, mlkem::SEED_SIZE)
    }
    if CIPHERTEXT_SIZE768 != mlkem::CIPHERTEXT_SIZE768 {
        t.common.errorf("CiphertextSize768 mismatch: got %d, want %d", CIPHERTEXT_SIZE768, mlkem::CIPHERTEXT_SIZE768)
    }
    if ENCAPSULATION_KEY_SIZE768 != mlkem::ENCAPSULATION_KEY_SIZE768 {
        t.common.errorf("EncapsulationKeySize768 mismatch: got %d, want %d", ENCAPSULATION_KEY_SIZE768, mlkem::ENCAPSULATION_KEY_SIZE768)
    }
    if CIPHERTEXT_SIZE1024 != mlkem::CIPHERTEXT_SIZE1024 {
        t.common.errorf("CiphertextSize1024 mismatch: got %d, want %d", CIPHERTEXT_SIZE1024, mlkem::CIPHERTEXT_SIZE1024)
    }
    if ENCAPSULATION_KEY_SIZE1024 != mlkem::ENCAPSULATION_KEY_SIZE1024 {
        t.common.errorf("EncapsulationKeySize1024 mismatch: got %d, want %d", ENCAPSULATION_KEY_SIZE1024, mlkem::ENCAPSULATION_KEY_SIZE1024)
    }
}
