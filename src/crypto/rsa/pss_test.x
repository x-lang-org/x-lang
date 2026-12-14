// Copyright 2013 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/crypto/rsa/pss_test.go
module rsa_test

import bufio
import compress.bzip2
import crypto
import crypto.internal.fips140
import crypto.rand
import crypto.rsa as .
import crypto.sha256
import crypto.sha512
import encoding.hex
import math.big
import os
import strconv
import strings
import testing

// test_pss_golden tests all the test vectors in pss-vect.txt from
// ftp://ftp.rsasecurity.com/pub/pkcs/pkcs-1/pkcs-1v2-1-vec.zip
export function test_pss_golden(mutable t: &testing::T) {
    let (mutable in_file, err) = os::open("testdata/pss-vect.txt.bz2")
    if err != nil {
        t.common.fatalf("Failed to open input file: %s", err)
    }
    defer in_file.close()
    // The pss-vect.txt file contains RSA keys and then a series of
    // signatures. A task is used to preprocess the input by merging
    // lines, removing spaces in hex values and identifying the start of
    // new keys and signature blocks.
    const NEW_KEY_MARKER = "START NEW KEY"
    const NEW_SIGNATURE_MARKER = "START NEW SIGNATURE"
    let values = Channel<string>::new()
    concurrently { function() {
        defer values.close()
        let mutable scanner = bufio::new_scanner(bzip2::new_reader(in_file))
        let mutable partial_value: string = ""
        let mutable last_was_value = true
        while scanner.scan() {
            let line = scanner.text()
            when {
                line.length() == 0 => {
                    if partial_value.length() > 0 {
                        values.send(strings::replace_all(partial_value, " ", ""))
                        partial_value = ""
                        last_was_value = true
                    }
                    continue
                }
                strings::has_prefix(line, "# ======") and last_was_value => {
                    values.send(NEW_KEY_MARKER)
                    last_was_value = false
                }
                strings::has_prefix(line, "# ------") and last_was_value => {
                    values.send(NEW_SIGNATURE_MARKER)
                    last_was_value = false
                }
                strings::has_prefix(line, "#") => {
                    continue
                }
                _ => {
                    partial_value += line
                }
            }
        }
        {
            let err = scanner.err()
            if err != nil {
                panic(err)
            }
        }
    }() }
    let mutable key: &PublicKey = nil
    let mutable hashed: [byte] = nil
    let hash = crypto::SHA1
    let h = hash.new()
    let opts = &PSSOptions { salt_length: PSS_SALT_LENGTH_EQUALS_HASH }
    for marker in values {
        when marker is {
            NEW_KEY_MARKER => {
                key = &PublicKey {}
                let (n_hex, ok) = values.receive()
                if not ok {
                    continue
                }
                key.n = big_from_hex(n_hex)
                key.e = int_from_hex(values.receive())
                {
                    let mutable i = 0
                    while i < 6 {
                        values.receive()
                        i += 1
                    }
                }
            }
            NEW_SIGNATURE_MARKER => {
                let msg = from_hex(values.receive())
                values.receive()
                let sig = from_hex(values.receive())
                h.reset()
                h.write(msg)
                hashed = h.sum(hashed[..<0])
                {
                    let err = verify_pss(key, hash, hashed, sig, opts)
                    if err != nil {
                        t.common.error(err)
                    }
                }
            }
            _ => {
                t.common.fatalf("unknown marker: %s", marker)
            }
        }
    }
}

// test_pss_open_ssl ensures that we can verify a PSS signature from OpenSSL with
// the default options. OpenSSL sets the salt length to be maximal.
export function test_pss_open_ssl(mutable t: &testing::T) {
    t.setenv("GODEBUG", "rsa1024min=0")
    let hash = crypto::SHA256
    let h = hash.new()
    h.write("testing" as [byte])
    let hashed = h.sum(nil)
    let sig: [byte] = [
        0x95, 0x59, 0x6f, 0xd3, 0x10, 0xa2, 0xe7, 0xa2, 0x92, 0x9d, 0x4a, 0x07, 0x2e, 0x2b, 0x27,
        0xcc, 0x06, 0xc2, 0x87, 0x2c, 0x52, 0xf0, 0x4a, 0xcc, 0x05, 0x94, 0xf2, 0xc3, 0x2e, 0x20,
        0xd7, 0x3e, 0x66, 0x62, 0xb5, 0x95, 0x2b, 0xa3, 0x93, 0x9a, 0x66, 0x64, 0x25, 0xe0, 0x74,
        0x66, 0x8c, 0x3e, 0x92, 0xeb, 0xc6, 0xe6, 0xc0, 0x44, 0xf3, 0xb4, 0xb4, 0x2e, 0x8c, 0x66,
        0x0a, 0x37, 0x9c, 0x69
    ]
    {
        let err = verify_pss(&test512_key.public_key, hash, hashed, sig, nil)
        if err != nil {
            t.common.error(err)
        }
    }
}

export function test_pss_nil_opts(t: &testing::T) {
    let hash = crypto::SHA256
    let h = hash.new()
    h.write("testing" as [byte])
    let hashed = h.sum(nil)
    sign_pss(rand::reader, rsa_private_key, hash, hashed, nil)
}

export function test_pss_signing(mutable t: &testing::T) {
    let salt_length_combinations: [struct { sign_salt_length: integer, verify_salt_length: integer, good: boolean, fips_good: boolean }] = [struct { sign_salt_length: integer, verify_salt_length: integer, good: boolean, fips_good: boolean } {
        sign_salt_length: PSS_SALT_LENGTH_AUTO,
        verify_salt_length: PSS_SALT_LENGTH_AUTO,
        good: true,
        fips_good: true,
    }, struct { sign_salt_length: integer, verify_salt_length: integer, good: boolean, fips_good: boolean } {
        sign_salt_length: PSS_SALT_LENGTH_EQUALS_HASH,
        verify_salt_length: PSS_SALT_LENGTH_AUTO,
        good: true,
        fips_good: true,
    }, struct { sign_salt_length: integer, verify_salt_length: integer, good: boolean, fips_good: boolean } {
        sign_salt_length: PSS_SALT_LENGTH_EQUALS_HASH,
        verify_salt_length: PSS_SALT_LENGTH_EQUALS_HASH,
        good: true,
        fips_good: true,
    }, struct { sign_salt_length: integer, verify_salt_length: integer, good: boolean, fips_good: boolean } {
        sign_salt_length: PSS_SALT_LENGTH_EQUALS_HASH,
        verify_salt_length: 8,
        good: false,
        fips_good: false,
    }, struct { sign_salt_length: integer, verify_salt_length: integer, good: boolean, fips_good: boolean } {
        sign_salt_length: 8,
        verify_salt_length: 8,
        good: true,
        fips_good: true,
    }, struct { sign_salt_length: integer, verify_salt_length: integer, good: boolean, fips_good: boolean } {
        sign_salt_length: 8,
        verify_salt_length: PSS_SALT_LENGTH_AUTO,
        good: true,
        fips_good: true,
    }, struct { sign_salt_length: integer, verify_salt_length: integer, good: boolean, fips_good: boolean } {
        sign_salt_length: 42,
        verify_salt_length: PSS_SALT_LENGTH_AUTO,
        good: true,
        fips_good: true,
    }, struct { sign_salt_length: integer, verify_salt_length: integer, good: boolean, fips_good: boolean } {
        sign_salt_length: PSS_SALT_LENGTH_AUTO,
        verify_salt_length: PSS_SALT_LENGTH_EQUALS_HASH,
        good: false,
        fips_good: true,
    }, struct { sign_salt_length: integer, verify_salt_length: integer, good: boolean, fips_good: boolean } {
        sign_salt_length: PSS_SALT_LENGTH_AUTO,
        verify_salt_length: 106,
        good: true,
        fips_good: false,
    }, struct { sign_salt_length: integer, verify_salt_length: integer, good: boolean, fips_good: boolean } {
        sign_salt_length: PSS_SALT_LENGTH_AUTO,
        verify_salt_length: 20,
        good: false,
        fips_good: true,
    }, struct { sign_salt_length: integer, verify_salt_length: integer, good: boolean, fips_good: boolean } {
        sign_salt_length: PSS_SALT_LENGTH_AUTO,
        verify_salt_length: -2,
        good: false,
        fips_good: false,
    }]
    let hash = crypto::SHA1
    let h = hash.new()
    h.write("testing" as [byte])
    let hashed = h.sum(nil)
    let mutable opts: PSSOptions = rsa::PSSOptions {}
    for (i, test) in salt_length_combinations {
        opts.salt_length = test.sign_salt_length
        let (sig, mutable err) = sign_pss(rand::reader, rsa_private_key, hash, hashed, &opts)
        if err != nil {
            t.common.errorf("#%d: error while signing: %s", i, err)
            continue
        }
        opts.salt_length = test.verify_salt_length
        err = verify_pss(&rsa_private_key.public_key, hash, hashed, sig, &opts)
        let mutable good = test.good
        if fips140::enabled {
            good = test.fips_good
        }
        if (err == nil) != good {
            t.common.errorf("#%d: bad result, wanted: %t, got: %s", i, test.good, err)
        }
    }
}

export function test_pss513(mutable t: &testing::T) {
    t.setenv("GODEBUG", "rsa1024min=0")
    let (mutable key, mutable err) = generate_key(rand::reader, 513)
    if err != nil {
        t.common.fatal(err)
    }
    let digest = sha256::sum256("message" as [byte])
    let mutable signature: [byte] = nil
    (signature, err) = key.sign(rand::reader, digest[..], &PSSOptions { salt_length: PSS_SALT_LENGTH_AUTO, hash: crypto::SHA256 })
    if err != nil {
        t.common.fatal(err)
    }
    err = verify_pss(&key.public_key, crypto::SHA256, digest[..], signature, nil)
    if err != nil {
        t.common.error(err)
    }
}

function big_from_hex(hex: string) -> &big::Int {
    let (n, ok) = (&big::Int {}).set_string(hex, 16)
    if not ok {
        panic("bad hex: " + hex)
    }
    return n
}

function int_from_hex(hex: string) -> integer {
    let (i, err) = strconv::parse_int(hex, 16, 32)
    if err != nil {
        panic(err)
    }
    return i as integer
}

function from_hex(hex_str: string) -> [byte] {
    let (s, err) = hex::decode_string(hex_str)
    if err != nil {
        panic(err)
    }
    return s
}

export function test_invalid_pss_salt_length(mutable t: &testing::T) {
    t.setenv("GODEBUG", "rsa1024min=0")
    let (mutable key, err) = generate_key(rand::reader, 245)
    if err != nil {
        t.common.fatal(err)
    }
    let digest = sha256::sum256("message" as [byte])
    {
        let (_, err) = sign_pss(rand::reader, key, crypto::SHA256, digest[..], &PSSOptions { salt_length: -2, hash: crypto::SHA256 })
        if err.error() != "crypto/rsa: invalid PSS salt length" {
            t.common.fatalf("SignPSS unexpected error: got %v, want %v", err, "crypto/rsa: invalid PSS salt length")
        }
    }
    {
        let err = verify_pss(&key.public_key, crypto::SHA256, [1, 2, 3], ([byte])::with_length(31), &PSSOptions { salt_length: -2 })
        if err == nil {
            t.common.fatal("VerifyPSS unexpected success")
        }
    }
}

export function test_hash_override(mutable t: &testing::T) {
    let digest = sha512::sum512("message" as [byte])
    let (sig, err) = sign_pss(rand::reader, test2048_key, crypto::SHA256, digest[..], &PSSOptions { hash: crypto::SHA512 })
    if err != nil {
        t.common.fatalf("SignPSS unexpected error: got %v, want nil", err)
    }
    {
        let err = verify_pss(&test2048_key.public_key, crypto::SHA512, digest[..], sig, &PSSOptions { hash: crypto::SHA256 })
        if err != nil {
            t.common.fatalf("VerifyPSS unexpected error: got %v, want nil", err)
        }
    }
}
