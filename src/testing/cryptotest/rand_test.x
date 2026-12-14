// Copyright 2025 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
//go:build !fips140v1.0

// Translated from go1.27.5 src/testing/cryptotest/rand_test.go
module cryptotest

import bytes
import crypto.ecdsa
import crypto.elliptic
import crypto.mlkem
import crypto.rand
import encoding.hex
import testing

export function test_set_global_random(mutable t: &testing::T) {
    let (seed1, _) = hex::decode_string("6ae6783f4fbde91b6eb88b73a48ed247dbe5882e2579683432c1bfc525454add" + "0cd87274d67084caaf0e0d36c8496db7fef55fe0e125750aa608d5e20ffc2d12")
    t.run("rand.Read", function(mutable t: &testing::T) {
        let buf = ([byte])::with_length(64)
        t.run("seed 1", function(mutable t: &testing::T) {
            set_global_random(t, 1)
            rand::read(buf)
            if not bytes::equal(buf, seed1) {
                t.common.errorf("rand.Read with seed 1 = %x; want %x", buf, seed1)
            }
            rand::read(buf)
            if bytes::equal(buf, seed1) {
                t.common.errorf("rand.Read with seed 1 returned same output twice: %x", buf)
            }
            set_global_random(t, 1)
            rand::read(buf)
            if not bytes::equal(buf, seed1) {
                t.common.errorf("rand.Read with seed 1 after reset = %x; want %x", buf, seed1)
            }
            set_global_random(t, 1)
        })
        rand::read(buf)
        if bytes::equal(buf, seed1) {
            t.common.errorf("rand.Read returned seeded output after test end")
        }
        t.run("seed 2", function(mutable t: &testing::T) {
            set_global_random(t, 2)
            rand::read(buf)
            if bytes::equal(buf, seed1) {
                t.common.errorf("rand.Read with seed 2 = %x; want different from %x", buf, seed1)
            }
        })
    })
    t.run("rand.Reader", function(mutable t: &testing::T) {
        let buf = ([byte])::with_length(64)
        t.run("seed 1", function(mutable t: &testing::T) {
            set_global_random(t, 1)
            rand::reader.read(buf)
            if not bytes::equal(buf, seed1) {
                t.common.errorf("rand.Reader.Read with seed 1 = %x; want %x", buf, seed1)
            }
            set_global_random(t, 1)
        })
        rand::reader.read(buf)
        if bytes::equal(buf, seed1) {
            t.common.errorf("rand.Reader.Read returned seeded output after test end")
        }
        let old_reader = rand::reader
        t.common.cleanup(function() {
            rand::reader = old_reader
        })
        rand::reader = bytes::new_reader(bytes::repeat([5], 64))
        t.run("seed 1 again", function(mutable t: &testing::T) {
            set_global_random(t, 1)
            rand::reader.read(buf)
            if not bytes::equal(buf, seed1) {
                t.common.errorf("rand.Reader.Read with seed 1 = %x; want %x", buf, seed1)
            }
        })
        rand::reader.read(buf)
        if not bytes::equal(buf, bytes::repeat([5], 64)) {
            t.common.errorf("rand.Reader not restored")
        }
    })
    t.run("mlkem.GenerateKey768", function(mutable t: &testing::T) {
        let (mutable exp, mutable err) = mlkem::new_decapsulation_key768(seed1)
        if err != nil {
            t.common.fatalf("mlkem.NewDecapsulationKey768: %v", err)
        }
        set_global_random(t, 1)
        let mutable got: &mlkem::DecapsulationKey768 = nil
        (got, err) = mlkem::generate_key768()
        if err != nil {
            t.common.fatalf("mlkem.GenerateKey768: %v", err)
        }
        {
            let got_bytes = got.bytes()
            if not bytes::equal(got_bytes, exp.bytes()) {
                t.common.errorf("mlkem.GenerateKey768 with seed 1 = %x; want %x", got_bytes, exp.bytes())
            }
        }
    })
    t.run("ecdsa.GenerateKey", function(mutable t: &testing::T) {
        let (mutable exp, mutable err) = ecdsa::parse_raw_private_key(elliptic::p384(), seed1[..<48])
        if err != nil {
            t.common.fatalf("ecdsa.ParseRawPrivateKey: %v", err)
        }
        set_global_random(t, 1)
        let mutable got: &ecdsa::PrivateKey = nil
        (got, err) = ecdsa::generate_key(elliptic::p384(), bytes::new_reader("this reader is ignored" as [byte]))
        if err != nil {
            t.common.fatalf("ecdsa.GenerateKey: %v", err)
        }
        if not got.equal(exp) {
            t.common.errorf("ecdsa.GenerateKey with seed 1 = %x; want %x", got.d.bytes(), exp.d.bytes())
        }
    })
    t.run("cryptocustomrand=1", function(mutable t: &testing::T) {
        t.setenv("GODEBUG", "cryptocustomrand=1")
        let mutable buf = ([byte])::with_length(49)
        buf[0] = 42
        {
            let mutable i = 2
            while i < 49 {
                buf[i] = 1
                i += 1
            }
        }
        let (mutable exp1, mutable err) = ecdsa::parse_raw_private_key(elliptic::p384(), buf[..<48])
        if err != nil {
            t.common.fatalf("ecdsa.ParseRawPrivateKey: %v", err)
        }
        let mutable exp2: &ecdsa::PrivateKey = nil
        (exp2, err) = ecdsa::parse_raw_private_key(elliptic::p384(), buf[1..<49])
        if err != nil {
            t.common.fatalf("ecdsa.ParseRawPrivateKey: %v", err)
        }
        let mutable seen = ([boolean; 2])::zero()
        {
            let mutable i = 0
            while i < 1000 {
                let r = bytes::new_reader(buf)
                let (mutable got, err) = ecdsa::generate_key(elliptic::p384(), r)
                if err != nil {
                    t.common.fatalf("ecdsa.GenerateKey: %v", err)
                }
                when {
                    got.equal(exp1) => {
                        seen[0] = true
                    }
                    got.equal(exp2) => {
                        seen[1] = true
                    }
                    _ => {
                        t.common.fatalf("ecdsa.GenerateKey with custom reader = %x; want %x or %x", got.d.bytes(), exp1.d.bytes(), exp2.d.bytes())
                    }
                }
                if seen[0] and seen[1] {
                    break
                }
                i += 1
            }
        }
        if not seen[0] or not seen[1] {
            t.common.errorf("ecdsa.GenerateKey with custom reader did not produce both expected keys")
        }
        set_global_random(t, 1)
        seen = ([boolean; 2])::zero()
        {
            let mutable i = 0
            while i < 1000 {
                let r = bytes::new_reader(buf)
                let (mutable got, err) = ecdsa::generate_key(elliptic::p384(), r)
                if err != nil {
                    t.common.fatalf("ecdsa.GenerateKey: %v", err)
                }
                when {
                    got.equal(exp1) => {
                        seen[0] = true
                    }
                    got.equal(exp2) => {
                        seen[1] = true
                    }
                    _ => {
                        t.common.fatalf("ecdsa.GenerateKey with custom reader and SetGlobalRandom = %x; want %x or %x", got.d.bytes(), exp1.d.bytes(), exp2.d.bytes())
                    }
                }
                if seen[0] and seen[1] {
                    break
                }
                i += 1
            }
        }
        if not seen[0] or not seen[1] {
            t.common.errorf("ecdsa.GenerateKey with custom reader and SetGlobalRandom did not produce both expected keys")
        }
    })
}
