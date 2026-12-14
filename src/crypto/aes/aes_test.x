// Copyright 2009 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/crypto/aes/aes_test.go
module aes

import crypto.internal.boring
import crypto.internal.cryptotest
import fmt
import testing

// Appendix B, C of FIPS 197: Cipher examples, Example vectors.
export struct CryptTest {
    key: [byte],
    in: [byte],
    out: [byte],
}

let encrypt_tests: [CryptTest] = [CryptTest { key: [0x2b, 0x7e, 0x15, 0x16, 0x28, 0xae, 0xd2, 0xa6, 0xab, 0xf7, 0x15, 0x88, 0x09, 0xcf, 0x4f, 0x3c], in: [0x32, 0x43, 0xf6, 0xa8, 0x88, 0x5a, 0x30, 0x8d, 0x31, 0x31, 0x98, 0xa2, 0xe0, 0x37, 0x07, 0x34], out: [0x39, 0x25, 0x84, 0x1d, 0x02, 0xdc, 0x09, 0xfb, 0xdc, 0x11, 0x85, 0x97, 0x19, 0x6a, 0x0b, 0x32] }, CryptTest { key: [0x00, 0x01, 0x02, 0x03, 0x04, 0x05, 0x06, 0x07, 0x08, 0x09, 0x0a, 0x0b, 0x0c, 0x0d, 0x0e, 0x0f], in: [0x00, 0x11, 0x22, 0x33, 0x44, 0x55, 0x66, 0x77, 0x88, 0x99, 0xaa, 0xbb, 0xcc, 0xdd, 0xee, 0xff], out: [0x69, 0xc4, 0xe0, 0xd8, 0x6a, 0x7b, 0x04, 0x30, 0xd8, 0xcd, 0xb7, 0x80, 0x70, 0xb4, 0xc5, 0x5a] }, CryptTest { key: [
    0x00, 0x01, 0x02, 0x03, 0x04, 0x05, 0x06, 0x07, 0x08, 0x09, 0x0a, 0x0b, 0x0c, 0x0d, 0x0e,
    0x0f, 0x10, 0x11, 0x12, 0x13, 0x14, 0x15, 0x16, 0x17
], in: [0x00, 0x11, 0x22, 0x33, 0x44, 0x55, 0x66, 0x77, 0x88, 0x99, 0xaa, 0xbb, 0xcc, 0xdd, 0xee, 0xff], out: [0xdd, 0xa9, 0x7c, 0xa4, 0x86, 0x4c, 0xdf, 0xe0, 0x6e, 0xaf, 0x70, 0xa0, 0xec, 0x0d, 0x71, 0x91] }, CryptTest { key: [
    0x00, 0x01, 0x02, 0x03, 0x04, 0x05, 0x06, 0x07, 0x08, 0x09, 0x0a, 0x0b, 0x0c, 0x0d, 0x0e,
    0x0f, 0x10, 0x11, 0x12, 0x13, 0x14, 0x15, 0x16, 0x17, 0x18, 0x19, 0x1a, 0x1b, 0x1c, 0x1d,
    0x1e, 0x1f
], in: [0x00, 0x11, 0x22, 0x33, 0x44, 0x55, 0x66, 0x77, 0x88, 0x99, 0xaa, 0xbb, 0xcc, 0xdd, 0xee, 0xff], out: [0x8e, 0xa2, 0xb7, 0xca, 0x51, 0x67, 0x45, 0xbf, 0xea, 0xfc, 0x49, 0x90, 0x4b, 0x49, 0x60, 0x89] }]

// Test Cipher Encrypt method against FIPS 197 examples.
export function test_cipher_encrypt(t: &testing::T) {
    cryptotest::test_all_implementations(t, "aes", test_cipher_encrypt_inner)
}

function test_cipher_encrypt_inner(mutable t: &testing::T) {
    for (i, tt) in encrypt_tests {
        let (c, err) = new_cipher(tt.key)
        if err != nil {
            t.common.errorf("NewCipher(%d bytes) = %s", tt.key.length(), err)
            continue
        }
        let out = ([byte])::with_length(tt.in.length())
        c.encrypt(out, tt.in)
        for (j, v) in out {
            if v != tt.out[j] {
                t.common.errorf("Cipher.Encrypt %d: out[%d] = %#x, want %#x", i, j, v, tt.out[j])
                break
            }
        }
    }
}

// Test Cipher Decrypt against FIPS 197 examples.
export function test_cipher_decrypt(t: &testing::T) {
    cryptotest::test_all_implementations(t, "aes", test_cipher_decrypt_inner)
}

function test_cipher_decrypt_inner(mutable t: &testing::T) {
    for (i, tt) in encrypt_tests {
        let (c, err) = new_cipher(tt.key)
        if err != nil {
            t.common.errorf("NewCipher(%d bytes) = %s", tt.key.length(), err)
            continue
        }
        let plain = ([byte])::with_length(tt.in.length())
        c.decrypt(plain, tt.out)
        for (j, v) in plain {
            if v != tt.in[j] {
                t.common.errorf("decryptBlock %d: plain[%d] = %#x, want %#x", i, j, v, tt.in[j])
                break
            }
        }
    }
}

// Test AES against the general cipher.Block interface tester
export function test_aes_block(t: &testing::T) {
    cryptotest::test_all_implementations(t, "aes", test_aes_block_inner)
}

function test_aes_block_inner(mutable t: &testing::T) {
    for keylen in [128, 192, 256] {
        t.run(fmt::sprintf("AES-%d", keylen), function(t: &testing::T) {
            cryptotest::test_block(t, keylen / 8, new_cipher)
        })
    }
}

export function test_extra_methods(mutable t: &testing::T) {
    if boring::ENABLED {
        t.common.skip("Go+BoringCrypto still uses the interface upgrades in crypto/cipher")
    }
    cryptotest::test_all_implementations(t, "aes", function(t: &testing::T) {
        let (mutable b, _) = new_cipher(([byte])::with_length(16))
        cryptotest::no_extra_methods(t, &b)
    })
}

export function benchmark_encrypt(mutable b: &testing::B) {
    b.run("AES-128", function(b: &testing::B) {
        benchmark_encrypt_inner(b, encrypt_tests[1])
    })
    b.run("AES-192", function(b: &testing::B) {
        benchmark_encrypt_inner(b, encrypt_tests[2])
    })
    b.run("AES-256", function(b: &testing::B) {
        benchmark_encrypt_inner(b, encrypt_tests[3])
    })
}

function benchmark_encrypt_inner(mutable b: &testing::B, tt: CryptTest) {
    let (c, err) = new_cipher(tt.key)
    if err != nil {
        b.common.fatal("NewCipher:", err)
    }
    let out = ([byte])::with_length(tt.in.length())
    b.set_bytes(out.length() as int64)
    b.reset_timer()
    {
        let mutable i = 0
        while i < b.n {
            c.encrypt(out, tt.in)
            i += 1
        }
    }
}

export function benchmark_decrypt(mutable b: &testing::B) {
    b.run("AES-128", function(b: &testing::B) {
        benchmark_decrypt_inner(b, encrypt_tests[1])
    })
    b.run("AES-192", function(b: &testing::B) {
        benchmark_decrypt_inner(b, encrypt_tests[2])
    })
    b.run("AES-256", function(b: &testing::B) {
        benchmark_decrypt_inner(b, encrypt_tests[3])
    })
}

function benchmark_decrypt_inner(mutable b: &testing::B, tt: CryptTest) {
    let (c, err) = new_cipher(tt.key)
    if err != nil {
        b.common.fatal("NewCipher:", err)
    }
    let out = ([byte])::with_length(tt.out.length())
    b.set_bytes(out.length() as int64)
    b.reset_timer()
    {
        let mutable i = 0
        while i < b.n {
            c.decrypt(out, tt.out)
            i += 1
        }
    }
}

export function benchmark_create_cipher(mutable b: &testing::B) {
    b.run("AES-128", function(b: &testing::B) {
        benchmark_create_cipher_inner(b, encrypt_tests[1])
    })
    b.run("AES-192", function(b: &testing::B) {
        benchmark_create_cipher_inner(b, encrypt_tests[2])
    })
    b.run("AES-256", function(b: &testing::B) {
        benchmark_create_cipher_inner(b, encrypt_tests[3])
    })
}

function benchmark_create_cipher_inner(mutable b: &testing::B, tt: CryptTest) {
    b.report_allocs()
    {
        let mutable i = 0
        while i < b.n {
            {
                let (_, err) = new_cipher(tt.key)
                if err != nil {
                    b.common.fatal(err)
                }
            }
            i += 1
        }
    }
}
