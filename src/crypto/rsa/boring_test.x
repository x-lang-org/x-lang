// Copyright 2017 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
//go:build boringcrypto
// Note: Can run these tests against the non-BoringCrypto
// version of the code by using "CGO_ENABLED=0 go test".

// Translated from go1.27.5 src/crypto/rsa/boring_test.go
module rsa

import crypto
import crypto.rand
import encoding.asn1
import encoding.hex
import math.big
import runtime
import runtime.debug
import sync
import testing

export function test_boring_asn1_marshal(mutable t: &testing::T) {
    t.setenv("GODEBUG", "rsa1024min=0")
    let (k, mutable err) = generate_key(rand::reader, 128)
    if err != nil {
        t.common.fatal(err)
    }
    (_, err) = asn1::marshal(k.public_key)
    if err != nil {
        t.common.fatal(err)
    }
}

export function test_boring_verify(mutable t: &testing::T) {
    let key = &PublicKey { big_from_hex("c4fdf7b40a5477f206e6ee278eaef888ca73bf9128a9eef9f2f1ddb8b7b71a4c07cfa241f028a04edb405e4d916c61d6beabc333813dc7b484d2b3c52ee233c6a79b1eea4e9cc51596ba9cd5ac5aeb9df62d86ea051055b79d03f8a4fa9f38386f5bd17529138f3325d46801514ea9047977e0829ed728e68636802796801be1"), 65537 }
    let hash = from_hex("019c5571724fb5d0e47a4260c940e9803ba05a44")
    let padded_hash = from_hex("3021300906052b0e03021a05000414019c5571724fb5d0e47a4260c940e9803ba05a44")
    let sig = from_hex("5edfbeb6a73e7225ad3cc52724e2872e04260d7daf0d693c170d8c4b243b8767bc7785763533febc62ec2600c30603c433c095453ede59ff2fcabeb84ce32e0ed9d5cf15ffcbc816202b64370d4d77c1e9077d74e94a16fb4fa2e5bec23a56d7a73cf275f91691ae1801a976fcde09e981a2f6327ac27ea1fecf3185df0d56")
    let mutable err = verify_pkcs1v15(key, 0, padded_hash, sig)
    if err == nil {
        t.common.errorf("raw: expected verification error")
    }
    err = verify_pkcs1v15(key, crypto::SHA1, hash, sig)
    if err == nil {
        t.common.errorf("sha1: expected verification error")
    }
}

export function benchmark_boring_verify(mutable b: &testing::B) {
    let key = &PublicKey { big_from_hex("c4fdf7b40a5477f206e6ee278eaef888ca73bf9128a9eef9f2f1ddb8b7b71a4c07cfa241f028a04edb405e4d916c61d6beabc333813dc7b484d2b3c52ee233c6a79b1eea4e9cc51596ba9cd5ac5aeb9df62d86ea051055b79d03f8a4fa9f38386f5bd17529138f3325d46801514ea9047977e0829ed728e68636802796801be1"), 65537 }
    let hash = from_hex("019c5571724fb5d0e47a4260c940e9803ba05a44")
    let sig = from_hex("5edfbeb6a73e7225ad3cc52724e2872e04260d7daf0d693c170d8c4b243b8767bc7785763533febc62ec2600c30603c433c095453ede59ff2fcabeb84ce32e0ed9d5cf15ffcbc816202b64370d4d77c1e9077d74e94a16fb4fa2e5bec23a56d7a73cf275f91691ae1801a976fcde09e981a2f6327ac27ea1fecf3185df0d56")
    b.report_allocs()
    {
        let mutable i = 0
        while i < b.n {
            let err = verify_pkcs1v15(key, crypto::SHA1, hash, sig)
            if err == nil {
                b.common.fatalf("sha1: expected verification error")
            }
            i += 1
        }
    }
}

export function test_boring_generate_key(mutable t: &testing::T) {
    let (k, err) = generate_key(rand::reader, 2048)
    if err != nil {
        t.common.fatal(err)
    }
    if k.precomputed.crt_values == nil {
        t.common.fatalf("GenerateKey: Precomputed.CRTValues = nil")
    }
}

export function test_boring_finalizers(mutable t: &testing::T) {
    if runtime::GOOS == "nacl" or runtime::GOOS == "js" {
        t.common.skipf("skipping on %s/%s", runtime::GOOS, runtime::GOARCH)
    }
    let (k, err) = generate_key(rand::reader, 2048)
    if err != nil {
        t.common.fatal(err)
    }
    defer debug::set_gc_percent(debug::set_gc_percent(10))
    {
        let mutable n = 0
        while n < 200 {
            priv_cache.clear()
            let mutable wg = sync::WaitGroup {}
            {
                let mutable i = 0
                while i < 10 {
                    wg.add(1)
                    concurrently { function() {
                        defer wg.done()
                        let sum = ([byte])::with_length(32)
                        let (_, err) = sign_pkcs1v15(rand::reader, k, crypto::SHA256, sum)
                        if err != nil {
                            panic(err)
                        }
                    }() }
                    i += 1
                }
            }
            wg.wait()
            n += 1
        }
    }
}

function big_from_hex(hex: string) -> &big::Int {
    let (n, ok) = (&big::Int {}).set_string(hex, 16)
    if not ok {
        panic("bad hex: " + hex)
    }
    return n
}

function from_hex(hex_str: string) -> [byte] {
    let (s, err) = hex::decode_string(hex_str)
    if err != nil {
        panic(err)
    }
    return s
}
