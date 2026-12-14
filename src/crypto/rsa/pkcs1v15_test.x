// Copyright 2009 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/crypto/rsa/pkcs1v15_test.go
module rsa_test

import bytes
import crypto
import crypto.rand
import crypto.rsa as .
import crypto.sha1
import crypto.sha256
import crypto.x509
import encoding.base64
import encoding.hex
import encoding.pem
import io
import testing
import testing.quick

function decode_base64(in: string) -> [byte] {
    let out = ([byte])::with_length(base64::std_encoding.decoded_len(in.length()))
    let (n, err) = base64::std_encoding.decode(out, in as [byte])
    if err != nil {
        return nil
    }
    return out[0..<n]
}

export struct DecryptPKCS1v15Test {
    in: string,
    out: string,
}

// These test vectors were generated with `openssl rsautl -pkcs -encrypt`
let decrypt_pkcs1v15_tests: [DecryptPKCS1v15Test] = [DecryptPKCS1v15Test { in: "gIcUIoVkD6ATMBk/u/nlCZCCWRKdkfjCgFdo35VpRXLduiKXhNz1XupLLzTXAybEq15juc+EgY5o0DHv/nt3yg==", out: "x" }, DecryptPKCS1v15Test { in: "Y7TOCSqofGhkRb+jaVRLzK8xw2cSo1IVES19utzv6hwvx+M8kFsoWQm5DzBeJCZTCVDPkTpavUuEbgp8hnUGDw==", out: "testing." }, DecryptPKCS1v15Test { in: "arReP9DJtEVyV2Dg3dDp4c/PSk1O6lxkoJ8HcFupoRorBZG+7+1fDAwT1olNddFnQMjmkb8vxwmNMoTAT/BFjQ==", out: "testing.\n" }, DecryptPKCS1v15Test { in: "WtaBXIoGC54+vH0NH0CHHE+dRDOsMc/6BrfFu2lEqcKL9+uDuWaf+Xj9mrbQCjjZcpQuX733zyok/jsnqe/Ftw==", out: "01234567890123456789012345678901234567890123456789012" }]

export function test_decrypt_pkcs1v15(mutable t: &testing::T) {
    t.setenv("GODEBUG", "rsa1024min=0")
    let decryption_funcs: [([byte]) -> ([byte], Error)] = [function(ciphertext: [byte]) -> ([byte], Error) {
        return decrypt_pkcs1v15(nil, test512_key, ciphertext)
    }, function(ciphertext: [byte]) -> ([byte], Error) {
        return test512_key.decrypt(nil, ciphertext, nil)
    }]
    for decrypt_func in decryption_funcs {
        for (i, test) in decrypt_pkcs1v15_tests {
            let (out, err) = decrypt_func(decode_base64(test.in))
            if err != nil {
                t.common.errorf("#%d error decrypting: %v", i, err)
            }
            let want = test.out as [byte]
            if not bytes::equal(out, want) {
                t.common.errorf("#%d got:%#v want:%#v", i, out, want)
            }
        }
    }
}

export function test_encrypt_pkcs1v15(mutable t: &testing::T) {
    let random = rand::reader
    let k = (rsa_private_key.public_key.n.bit_len() + 7) / 8
    let try_encrypt_decrypt = function(mutable in: [byte], blind: boolean) -> boolean {
        if in.length() > k - 11 {
            in = in[0..<k - 11]
        }
        let (ciphertext, mutable err) = encrypt_pkcs1v15(random, &rsa_private_key.public_key, in)
        if err != nil {
            t.common.errorf("error encrypting: %s", err)
            return false
        }
        let mutable rand: io::Reader = nil
        if not blind {
            rand = nil
        } else {
            rand = random
        }
        let mutable plaintext: [byte] = nil
        (plaintext, err) = decrypt_pkcs1v15(rand, rsa_private_key, ciphertext)
        if err != nil {
            t.common.errorf("error decrypting: %s", err)
            return false
        }
        if not bytes::equal(plaintext, in) {
            t.common.errorf("output mismatch: %#v %#v", plaintext, in)
            return false
        }
        return true
    }
    let mutable config = &quick::Config {}
    if testing::short() {
        config.max_count = 10
    }
    quick::check(try_encrypt_decrypt, config)
}

// These test vectors were generated with `openssl rsautl -pkcs -encrypt`
let decrypt_pkcs1v15_session_key_tests: [DecryptPKCS1v15Test] = [DecryptPKCS1v15Test { in: "e6ukkae6Gykq0fKzYwULpZehX+UPXYzMoB5mHQUDEiclRbOTqas4Y0E6nwns1BBpdvEJcilhl5zsox/6DtGsYg==", out: "1234" }, DecryptPKCS1v15Test { in: "Dtis4uk/q/LQGGqGk97P59K03hkCIVFMEFZRgVWOAAhxgYpCRG0MX2adptt92l67IqMki6iVQyyt0TtX3IdtEw==", out: "FAIL" }, DecryptPKCS1v15Test { in: "LIyFyCYCptPxrvTxpol8F3M7ZivlMsf53zs0vHRAv+rDIh2YsHS69ePMoPMe3TkOMZ3NupiL3takPxIs1sK+dw==", out: "abcd" }, DecryptPKCS1v15Test { in: "bafnobel46bKy76JzqU/RIVOH0uAYvzUtauKmIidKgM0sMlvobYVAVQPeUQ/oTGjbIZ1v/6Gyi5AO4DtHruGdw==", out: "FAIL" }]

export function test_encrypt_pkcs1v15_session_key(mutable t: &testing::T) {
    t.setenv("GODEBUG", "rsa1024min=0")
    for (i, test) in decrypt_pkcs1v15_session_key_tests {
        let key = "FAIL" as [byte]
        let err = decrypt_pkcs1v15_session_key(nil, test512_key, decode_base64(test.in), key)
        if err != nil {
            t.common.errorf("#%d error decrypting", i)
        }
        let want = test.out as [byte]
        if not bytes::equal(key, want) {
            t.common.errorf("#%d got:%#v want:%#v", i, key, want)
        }
    }
}

export function test_encrypt_pkcs1v15_decrypter_session_key(mutable t: &testing::T) {
    t.setenv("GODEBUG", "rsa1024min=0")
    for (i, test) in decrypt_pkcs1v15_session_key_tests {
        let (plaintext, err) = test512_key.decrypt(rand::reader, decode_base64(test.in), &PKCS1v15DecryptOptions { session_key_len: 4 })
        if err != nil {
            t.common.fatalf("#%d: error decrypting: %s", i, err)
        }
        if plaintext.length() != 4 {
            t.common.fatalf("#%d: incorrect length plaintext: got %d, want 4", i, plaintext.length())
        }
        if test.out != "FAIL" and not bytes::equal(plaintext, test.out as [byte]) {
            t.common.errorf("#%d: incorrect plaintext: got %x, want %x", i, plaintext, test.out)
        }
    }
}

export function test_non_zero_random_bytes(mutable t: &testing::T) {
    let random = rand::reader
    let b = ([byte])::with_length(512)
    let err = non_zero_random_bytes(b, random)
    if err != nil {
        t.common.errorf("returned error: %s", err)
    }
    for b in b {
        if b == 0 {
            t.common.errorf("Zero octet found")
            return
        }
    }
}

struct SignPKCS1v15Test {
    in: string,
    out: string,
}

// These vectors have been tested with
// `openssl rsautl -verify -inkey pk -in signature | hexdump -C`
let sign_pkcs1v15_tests: [SignPKCS1v15Test] = [SignPKCS1v15Test { in: "Test.\n", out: "a4f3fa6ea93bcdd0c57be020c1193ecbfd6f200a3d95c409769b029578fa0e336ad9a347600e40d3ae823b8c7e6bad88cc07c1d54c3a1523cbbb6d58efc362ae" }]

export function test_sign_pkcs1v15(mutable t: &testing::T) {
    t.setenv("GODEBUG", "rsa1024min=0")
    for (i, test) in sign_pkcs1v15_tests {
        let h = sha1::new()
        h.write(test.in as [byte])
        let digest = h.sum(nil)
        let (s, err) = sign_pkcs1v15(nil, test512_key, crypto::SHA1, digest)
        if err != nil {
            t.common.errorf("#%d %s", i, err)
        }
        let (expected, _) = hex::decode_string(test.out)
        if not bytes::equal(s, expected) {
            t.common.errorf("#%d got: %x want: %x", i, s, expected)
        }
    }
}

export function test_verify_pkcs1v15(mutable t: &testing::T) {
    t.setenv("GODEBUG", "rsa1024min=0")
    for (i, test) in sign_pkcs1v15_tests {
        let h = sha1::new()
        h.write(test.in as [byte])
        let digest = h.sum(nil)
        let (sig, _) = hex::decode_string(test.out)
        let err = verify_pkcs1v15(&test512_key.public_key, crypto::SHA1, digest, sig)
        if err != nil {
            t.common.errorf("#%d %s", i, err)
        }
    }
}

export function test_overlong_message_pkcs1v15(mutable t: &testing::T) {
    t.setenv("GODEBUG", "rsa1024min=0")
    let ciphertext = decode_base64("fjOVdirUzFoLlukv80dBllMLjXythIf22feqPrNo0YoIjzyzyoMFiLjAc/Y4krkeZ11XFThIrEvw\nkRiZcCq5ng==")
    let (_, err) = decrypt_pkcs1v15(nil, test512_key, ciphertext)
    if err == nil {
        t.common.error("RSA decrypted a message that was too long.")
    }
}

export function test_unpadded_signature(mutable t: &testing::T) {
    t.setenv("GODEBUG", "rsa1024min=0")
    let msg = "Thu Dec 19 18:06:16 EST 2013\n" as [byte]
    let expected_sig = decode_base64("pX4DR8azytjdQ1rtUiC040FjkepuQut5q2ZFX1pTjBrOVKNjgsCDyiJDGZTCNoh9qpXYbhl7iEym30BWWwuiZg==")
    let (sig, err) = sign_pkcs1v15(nil, test512_key, 0 as crypto::Hash, msg)
    if err != nil {
        t.common.fatalf("SignPKCS1v15 failed: %s", err)
    }
    if not bytes::equal(sig, expected_sig) {
        t.common.fatalf("signature is not expected value: got %x, want %x", sig, expected_sig)
    }
    {
        let err = verify_pkcs1v15(&test512_key.public_key, 0 as crypto::Hash, msg, sig)
        if err != nil {
            t.common.fatalf("signature failed to verify: %s", err)
        }
    }
}

export function test_short_session_key(mutable t: &testing::T) {
    let (ciphertext, err) = encrypt_pkcs1v15(rand::reader, &rsa_private_key.public_key, [1])
    if err != nil {
        t.common.fatalf("Failed to encrypt short message: %s", err)
    }
    let key: [byte; 32] = ([byte; 32])::zero()
    {
        let err = decrypt_pkcs1v15_session_key(nil, rsa_private_key, ciphertext, key[..])
        if err != nil {
            t.common.fatalf("Failed to decrypt short message: %s", err)
        }
    }
    for v in key {
        if v != 0 {
            t.common.fatal("key was modified when ciphertext was invalid")
        }
    }
}

function parse_public_key(s: string) -> &PublicKey {
    let (p, _) = pem::decode(s as [byte])
    let (k, err) = x509::parse_pkcs1_public_key(p.bytes)
    if err != nil {
        panic(err)
    }
    return k
}

export function test_short_pkcs1v15_signature(mutable t: &testing::T) {
    let pub = parse_public_key("-----BEGIN RSA PUBLIC KEY-----\nMEgCQQCd9BVzo775lkohasxjnefF1nCMcNoibqIWEVDe/K7M2GSoO4zlSQB+gkix\nO3AnTcdHB51iaZpWfxPSnew8yfulAgMBAAE=\n-----END RSA PUBLIC KEY-----")
    let (sig, mutable err) = hex::decode_string("193a310d0dcf64094c6e3a00c8219b80ded70535473acff72c08e1222974bb24a93a535b1dc4c59fc0e65775df7ba2007dd20e9193f4c4025a18a7070aee93")
    if err != nil {
        t.common.fatalf("failed to decode signature: %s", err)
    }
    let h = sha256::sum256("hello" as [byte])
    err = verify_pkcs1v15(pub, crypto::SHA256, h[..], sig)
    if err == nil {
        t.common.fatal("VerifyPKCS1v15 accepted a truncated signature")
    }
}
