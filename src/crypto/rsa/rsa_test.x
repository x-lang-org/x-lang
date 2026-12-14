// Copyright 2009 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/crypto/rsa/rsa_test.go
module rsa_test

import bufio
import bytes
import crypto
import crypto.internal.boring
import crypto.internal.cryptotest
import crypto.internal.fips140
import crypto.internal.fips140.ecdsa
import crypto.rand
import crypto.rsa as .
import crypto.sha1
import crypto.sha256
import crypto.sha512
import crypto.x509
import encoding.binary
import encoding.hex
import encoding.json
import encoding.pem
import flag
import fmt
import io
import math.big
import os
import slices
import strings
import testing

export function test_key_generation(mutable t: &testing::T) {
    let mutable sizes = [128, 512, 1024, 2048, 3072, 4096]
    if testing::short() {
        sizes = sizes[..<2]
    }
    for size in sizes {
        t.run(fmt::sprintf("%d", size), function(mutable t: &testing::T) {
            if size < 1024 {
                let (_, err) = generate_key(rand::reader, size)
                if err == nil {
                    t.common.errorf("GenerateKey(%d) succeeded without GODEBUG", size)
                }
                t.setenv("GODEBUG", "rsa1024min=0")
            }
            let (mutable priv, err) = generate_key(rand::reader, size)
            if err != nil {
                t.common.errorf("GenerateKey(%d): %v", size, err)
            }
            {
                let bits = priv.public_key.n.bit_len()
                if bits != size {
                    t.common.errorf("key too short (%d vs %d)", bits, size)
                }
            }
            test_key_basics(t, priv)
        })
    }
}

export function test3_prime_key_generation(mutable t: &testing::T) {
    let mutable size = 1024
    if testing::short() {
        t.setenv("GODEBUG", "rsa1024min=0")
        size = 256
    }
    let (priv, err) = generate_multi_prime_key(rand::reader, 3, size)
    if err != nil {
        t.common.errorf("failed to generate key")
    }
    test_key_basics(t, priv)
}

export function test4_prime_key_generation(mutable t: &testing::T) {
    let mutable size = 1024
    if testing::short() {
        t.setenv("GODEBUG", "rsa1024min=0")
        size = 256
    }
    let (priv, err) = generate_multi_prime_key(rand::reader, 4, size)
    if err != nil {
        t.common.errorf("failed to generate key")
    }
    test_key_basics(t, priv)
}

export function test_n_prime_key_generation(mutable t: &testing::T) {
    t.setenv("GODEBUG", "rsa1024min=0")
    let mutable prime_size = 64
    let mutable max_n = 24
    if testing::short() {
        prime_size = 16
        max_n = 16
    }
    {
        let mutable n = 5
        while n < max_n {
            let (priv, err) = generate_multi_prime_key(rand::reader, n, 64 + n * prime_size)
            if err == nil {
                test_key_basics(t, priv)
            } else {
                t.common.errorf("failed to generate %d-prime key", n)
            }
            n += 1
        }
    }
}

export function test_impossible_key_generation(mutable t: &testing::T) {
    t.setenv("GODEBUG", "rsa1024min=0")
    {
        let mutable i = 0
        while i < 32 {
            generate_key(rand::reader, i)
            generate_multi_prime_key(rand::reader, 3, i)
            generate_multi_prime_key(rand::reader, 4, i)
            generate_multi_prime_key(rand::reader, 5, i)
            i += 1
        }
    }
}

export function test_tiny_key_generation(mutable t: &testing::T) {
    if testing::short() {
        t.common.skip("skipping in short mode")
    }
    t.setenv("GODEBUG", "rsa1024min=0")
    for _ in 0..<10000 {
        let (mutable k, err) = generate_key(rand::reader, 32)
        if err != nil {
            t.common.fatalf("GenerateKey(32): %v", err)
        }
        {
            let err = k.validate()
            if err != nil {
                t.common.fatalf("Validate(32): %v", err)
            }
        }
    }
}

// test_key_generation_vectors tests RSA key generation against the
// c2sp.org/det-keygen test vectors. See the comment on
// [crypto/internal/fips140/rsa.GenerateKey] for more details.
export function test_key_generation_vectors(mutable t: &testing::T) {
    cryptotest::must_minimum_fips140_module_version(t, "v1.28.0")
    let mutable vectors: [struct { export bits: integer, export seed: [byte], export pkcs8: [byte] }] = nil
    let (mutable f, err) = os::open("testdata/det-keygen.json")
    if err != nil {
        t.common.fatalf("failed to open det-keygen.json: %v", err)
    }
    defer f.close()
    {
        let err = json::new_decoder(f).decode(&vectors)
        if err != nil {
            t.common.fatalf("failed to decode keygen.json: %v", err)
        }
    }
    for (i, v) in vectors {
        t.run(fmt::sprintf("%d", i), function(mutable t: &testing::T) {
            t.setenv("GODEBUG", "cryptocustomrand=1")
            let mutable pers = "det RSA key gen" as [byte]
            pers = binary::big_endian.append_uint16(pers, v.bits as uint16)
            let mutable drbg = ecdsa::testing_only_new_drbg(sha256::new, v.seed, nil, pers)
            let rng = &KeyGenTestReader { next: function(p: [byte]) -> Error {
                drbg.generate(p)
                return nil
            } }
            let (priv, mutable err) = generate_key(rng, v.bits)
            if err != nil {
                t.common.fatalf("GenerateKey: %v", err)
            }
            test_key_basics(t, priv)
            let mutable der: [byte] = nil
            (der, err) = x509::marshal_pkcs8_private_key(priv)
            if err != nil {
                t.common.fatalf("MarshalPKCS8PrivateKey: %v", err)
            }
            if not bytes::equal(der, v.pkcs8) {
                t.common.errorf("PKCS8 mismatch:\n%s\nvs\n\n%s", hex::dump(der), hex::dump(v.pkcs8))
            }
        })
    }
}

struct KeyGenTestReader {
    next: ([byte]) -> Error,
}

export function (r: &KeyGenTestReader).read(p: [byte]) -> (integer, Error) {
    if p.length() == 1 {
        return (1, nil)
    }
    {
        let err = r.next(p)
        if err != nil {
            return (0, err)
        }
    }
    return (p.length(), nil)
}

export function test_gnu_tls_key(mutable t: &testing::T) {
    t.setenv("GODEBUG", "rsa1024min=0")
    let priv = parse_key(testing_key("-----BEGIN RSA TESTING KEY-----\nMGECAQACEQDar8EuoZuSosYtE9SeXSyPAgMBAAECEBf7XDET8e6jjTcfO7y/sykC\nCQDozXjCjkBzLQIJAPB6MqNbZaQrAghbZTdQoko5LQIIUp9ZiKDdYjMCCCCpqzmX\nd8Y7\n-----END RSA TESTING KEY-----"))
    test_key_basics(t, priv)
}

function test_key_basics(mutable t: &testing::T, mutable priv: &PrivateKey) {
    defer function() {
        if t.common.failed() {
            t.common.logf("failed key: %#v", priv)
        }
    }()
    {
        let err = priv.validate()
        if err != nil {
            t.common.errorf("Validate() failed: %s", err)
        }
    }
    if priv.d.cmp(priv.public_key.n) > 0 {
        t.common.errorf("private exponent too large")
    }
    let msg = "hi!" as [byte]
    let (enc, mutable err) = encrypt_pkcs1v15(rand::reader, &priv.public_key, msg)
    if err != nil {
        t.common.errorf("EncryptPKCS1v15: %v", err)
        return
    }
    let mutable dec: [byte] = nil
    (dec, err) = decrypt_pkcs1v15(nil, priv, enc)
    if err != nil {
        t.common.errorf("DecryptPKCS1v15: %v", err)
        return
    }
    if not bytes::equal(dec, msg) {
        t.common.errorf("got:%x want:%x (%+v)", dec, msg, priv)
    }
}

export function test_allocations(mutable t: &testing::T) {
    cryptotest::skip_test_allocations(t)
    let m = "Hello Gophers" as [byte]
    let (c, err) = encrypt_pkcs1v15(rand::reader, &test2048_key.public_key, m)
    if err != nil {
        t.common.fatal(err)
    }
    {
        let allocs = testing::allocs_per_run(100, function() {
            let (p, err) = decrypt_pkcs1v15(nil, test2048_key, c)
            if err != nil {
                t.common.fatal(err)
            }
            if not bytes::equal(p, m) {
                t.common.fatalf("unexpected output: %q", p)
            }
        })
        if allocs > 10 {
            t.common.errorf("expected less than 10 allocations, got %0.1f", allocs)
        }
    }
}

let all_flag = flag::bool("all", false, "test all key sizes up to 2048")

export function test_everything(mutable t: &testing::T) {
    if testing::short() {
        for key in [test1024_key, test2048_key] {
            t.run(fmt::sprintf("%d", key.public_key.n.bit_len()), function(mutable t: &testing::T) {
                t.parallel()
                test_everything_inner(t, key)
            })
        }
        return
    }
    t.setenv("GODEBUG", "rsa1024min=0")
    let min = 32
    let mutable max = 560
    if *all_flag {
        max = 2048
    }
    {
        let mutable size = min
        while size <= max {
            t.run(fmt::sprintf("%d", size), function(mutable t: &testing::T) {
                t.parallel()
                let (mutable priv, err) = generate_key(rand::reader, size)
                if err != nil {
                    t.common.fatalf("GenerateKey(%d): %v", size, err)
                }
                {
                    let bits = priv.public_key.n.bit_len()
                    if bits != size {
                        t.common.errorf("key too short (%d vs %d)", bits, size)
                    }
                }
                test_everything_inner(t, priv)
            })
            size += 1
        }
    }
}

function test_everything_inner(mutable t: &testing::T, mutable priv: &PrivateKey) {
    let validate_err = priv.validate()
    if validate_err != nil and priv.primes.length() >= 2 {
        t.common.errorf("Validate() failed: %s", validate_err)
    }
    let msg = "test" as [byte]
    let (mutable enc, mutable err) = encrypt_pkcs1v15(rand::reader, &priv.public_key, msg)
    if err == err_message_too_long {
        t.common.log("key too small for EncryptPKCS1v15")
    } else if err != nil {
        t.common.errorf("EncryptPKCS1v15: %v", err)
    }
    if err == nil {
        let (dec, mutable err) = decrypt_pkcs1v15(nil, priv, enc)
        if err != nil {
            t.common.errorf("DecryptPKCS1v15: %v", err)
        }
        err = decrypt_pkcs1v15_session_key(nil, priv, enc, ([byte])::with_length(4))
        if err != nil {
            t.common.errorf("DecryptPKCS1v15SessionKey: %v", err)
        }
        if not bytes::equal(dec, msg) {
            t.common.errorf("got:%x want:%x (%+v)", dec, msg, priv)
        }
    }
    let label = "label" as [byte]
    (enc, err) = encrypt_oaep(sha256::new(), rand::reader, &priv.public_key, msg, label)
    if err == err_message_too_long {
        t.common.log("key too small for EncryptOAEP")
    } else if err != nil {
        t.common.errorf("EncryptOAEP: %v", err)
    }
    if err == nil {
        let (dec, err) = decrypt_oaep(sha256::new(), nil, priv, enc, label)
        if err != nil {
            t.common.errorf("DecryptOAEP: %v", err)
        }
        if not bytes::equal(dec, msg) {
            t.common.errorf("got:%x want:%x (%+v)", dec, msg, priv)
        }
    }
    const HASH_MSG = "crypto/rsa: input must be hashed message"
    let mutable sig: [byte] = nil
    (sig, err) = sign_pkcs1v15(nil, priv, crypto::SHA256, msg)
    if err == nil or err.error() != HASH_MSG {
        t.common.errorf("SignPKCS1v15 with bad hash: err = %q, want %q", err, HASH_MSG)
    }
    let mutable hash = sha256::sum256(msg)
    (sig, err) = sign_pkcs1v15(nil, priv, crypto::SHA256, hash[..])
    if err == err_message_too_long {
        t.common.log("key too small for SignPKCS1v15")
    } else if err != nil {
        t.common.errorf("SignPKCS1v15: %v", err)
    }
    if err == nil {
        err = verify_pkcs1v15(&priv.public_key, crypto::SHA256, hash[..], sig)
        if err != nil {
            t.common.errorf("VerifyPKCS1v15: %v", err)
        }
        sig[1] ^= 0x80
        err = verify_pkcs1v15(&priv.public_key, crypto::SHA256, hash[..], sig)
        if err == nil {
            t.common.errorf("VerifyPKCS1v15 success for tampered signature")
        }
        sig[1] ^= 0x80
        hash[1] ^= 0x80
        err = verify_pkcs1v15(&priv.public_key, crypto::SHA256, hash[..], sig)
        if err == nil {
            t.common.errorf("VerifyPKCS1v15 success for tampered message")
        }
        hash[1] ^= 0x80
    }
    let mutable opts = &PSSOptions { salt_length: PSS_SALT_LENGTH_AUTO }
    (sig, err) = sign_pss(rand::reader, priv, crypto::SHA256, hash[..], opts)
    if err == err_message_too_long {
        t.common.log("key too small for SignPSS with PSSSaltLengthAuto")
    } else if err != nil {
        t.common.errorf("SignPSS: %v", err)
    }
    if err == nil {
        err = verify_pss(&priv.public_key, crypto::SHA256, hash[..], sig, opts)
        if err != nil {
            t.common.errorf("VerifyPSS: %v", err)
        }
        sig[1] ^= 0x80
        err = verify_pss(&priv.public_key, crypto::SHA256, hash[..], sig, opts)
        if err == nil {
            t.common.errorf("VerifyPSS success for tampered signature")
        }
        sig[1] ^= 0x80
        hash[1] ^= 0x80
        err = verify_pss(&priv.public_key, crypto::SHA256, hash[..], sig, opts)
        if err == nil {
            t.common.errorf("VerifyPSS success for tampered message")
        }
        hash[1] ^= 0x80
    }
    opts.salt_length = PSS_SALT_LENGTH_EQUALS_HASH
    (sig, err) = sign_pss(rand::reader, priv, crypto::SHA256, hash[..], opts)
    if err == err_message_too_long {
        t.common.log("key too small for SignPSS with PSSSaltLengthEqualsHash")
    } else if err != nil {
        t.common.errorf("SignPSS: %v", err)
    }
    if err == nil {
        err = verify_pss(&priv.public_key, crypto::SHA256, hash[..], sig, opts)
        if err != nil {
            t.common.errorf("VerifyPSS: %v", err)
        }
        sig[1] ^= 0x80
        err = verify_pss(&priv.public_key, crypto::SHA256, hash[..], sig, opts)
        if err == nil {
            t.common.errorf("VerifyPSS success for tampered signature")
        }
        sig[1] ^= 0x80
        hash[1] ^= 0x80
        err = verify_pss(&priv.public_key, crypto::SHA256, hash[..], sig, opts)
        if err == nil {
            t.common.errorf("VerifyPSS success for tampered message")
        }
        hash[1] ^= 0x80
    }
    let mutable c = bytes::repeat([0xff], priv.public_key.size())
    err = verify_pss(&priv.public_key, crypto::SHA256, hash[..], c, opts)
    if err == nil {
        t.common.errorf("VerifyPSS accepted a large signature")
    }
    (_, err) = decrypt_pkcs1v15(nil, priv, c)
    if err == nil {
        t.common.errorf("DecryptPKCS1v15 accepted a large ciphertext")
    }
    c = c.appending(0xff)
    err = verify_pss(&priv.public_key, crypto::SHA256, hash[..], c, opts)
    if err == nil {
        t.common.errorf("VerifyPSS accepted a long signature")
    }
    (_, err) = decrypt_pkcs1v15(nil, priv, c)
    if err == nil {
        t.common.errorf("DecryptPKCS1v15 accepted a long ciphertext")
    }
    if validate_err == nil {
        let (der, mutable err) = x509::marshal_pkcs8_private_key(priv)
        if err != nil {
            t.common.errorf("MarshalPKCS8PrivateKey: %v", err)
        }
        let mutable key: any = nil
        (key, err) = x509::parse_pkcs8_private_key(der)
        if err != nil {
            t.common.errorf("ParsePKCS8PrivateKey: %v", err)
        }
        if not (assert_as<&PrivateKey>(key)).equal(priv) {
            t.common.errorf("private key mismatch")
        }
    }
    let mutable der: [byte] = nil
    (der, err) = x509::marshal_pkix_public_key(&priv.public_key)
    if err != nil {
        t.common.errorf("MarshalPKIXPublicKey: %v", err)
    }
    let mutable pub: any = nil
    (pub, err) = x509::parse_pkix_public_key(der)
    if err != nil {
        t.common.errorf("ParsePKIXPublicKey: %v", err)
    }
    if not (assert_as<&PublicKey>(pub)).equal(&priv.public_key) {
        t.common.errorf("public key mismatch")
    }
}

export function test_key_too_small(mutable t: &testing::T) {
    let check_err = function(err: Error) {
        t.common.helper()
        if err == nil {
            t.common.error("expected error")
        }
        if not strings::contains(err.error(), "insecure") {
            t.common.errorf("unexpected error: %v", err)
        }
    }
    let check_err2 = function(_: [byte], err: Error) {
        t.common.helper()
        check_err(err)
    }
    let buf = ([byte])::with_length(512 / 8)
    check_err2(test512_key.sign(rand::reader, buf, crypto::SHA512))
    check_err2(test512_key.sign(rand::reader, buf, &PSSOptions { salt_length: PSS_SALT_LENGTH_EQUALS_HASH }))
    check_err2(test512_key.decrypt(rand::reader, buf, &PKCS1v15DecryptOptions {}))
    check_err2(test512_key.decrypt(rand::reader, buf, &OAEPOptions { hash: crypto::SHA512 }))
    check_err(verify_pkcs1v15(&test512_key.public_key, crypto::SHA512, buf, buf))
    check_err(verify_pss(&test512_key.public_key, crypto::SHA512, buf, buf, &PSSOptions { salt_length: PSS_SALT_LENGTH_EQUALS_HASH }))
    check_err2(sign_pkcs1v15(rand::reader, test512_key, crypto::SHA512, buf))
    check_err2(sign_pss(rand::reader, test512_key, crypto::SHA512, buf, &PSSOptions { salt_length: PSS_SALT_LENGTH_EQUALS_HASH }))
    check_err2(encrypt_pkcs1v15(rand::reader, &test512_key.public_key, buf))
    check_err2(encrypt_oaep(sha512::new(), rand::reader, &test512_key.public_key, buf, nil))
    check_err2(decrypt_pkcs1v15(nil, test512_key, buf))
    check_err2(decrypt_oaep(sha512::new(), nil, test512_key, buf, nil))
    check_err(decrypt_pkcs1v15_session_key(nil, test512_key, buf, buf))
}

function testing_key(s: string) -> string {
    return strings::replace_all(s, "TESTING KEY", "PRIVATE KEY")
}

function parse_key(s: string) -> &PrivateKey {
    let (p, _) = pem::decode(s as [byte])
    if p.type == "PRIVATE KEY" {
        let (k, err) = x509::parse_pkcs8_private_key(p.bytes)
        if err != nil {
            panic(err)
        }
        return assert_as<&PrivateKey>(k)
    }
    let (k, err) = x509::parse_pkcs1_private_key(p.bytes)
    if err != nil {
        panic(err)
    }
    return k
}

let mutable rsa_private_key = test1024_key

let mutable test512_key = parse_key(testing_key("-----BEGIN RSA TESTING KEY-----\nMIIBOgIBAAJBALKZD0nEffqM1ACuak0bijtqE2QrI/KLADv7l3kK3ppMyCuLKoF0\nfd7Ai2KW5ToIwzFofvJcS/STa6HA5gQenRUCAwEAAQJBAIq9amn00aS0h/CrjXqu\n/ThglAXJmZhOMPVn4eiu7/ROixi9sex436MaVeMqSNf7Ex9a8fRNfWss7Sqd9eWu\nRTUCIQDasvGASLqmjeffBNLTXV2A5g4t+kLVCpsEIZAycV5GswIhANEPLmax0ME/\nEO+ZJ79TJKN5yiGBRsv5yvx5UiHxajEXAiAhAol5N4EUyq6I9w1rYdhPMGpLfk7A\nIU2snfRJ6Nq2CQIgFrPsWRCkV+gOYcajD17rEqmuLrdIRexpg8N1DOSXoJ8CIGlS\ntAboUGBxTDq3ZroNism3DaMIbKPyYrAqhKov1h5V\n-----END RSA TESTING KEY-----"))

let test512_key_two = parse_key(testing_key("-----BEGIN TESTING KEY-----\nMIIBVgIBADANBgkqhkiG9w0BAQEFAASCAUAwggE8AgEAAkEA0wLCoguSfgskR8tY\nFh2AzXQzBpSEmPucxtVe93HzPdQpxvtSTvZe5kIsdvPc7QZ0dCc/qbnUBRbuGIAl\nIr0c9QIDAQABAkAzul+AXhnhcFXKi9ziPwVOWIgRuuLupe//BluriXG53BEBSVrV\nHr7qFqwnSLSLroMzqhZwoqyRgjsLYyGEHDGBAiEA8T0sDPuht3w2Qv61IAvBwjLH\nH4HXjRUEWYRn1XjHqAUCIQDf7BYlANRqFfvg1YK3VCM4YyK2mH1UivDi8wdPlJRk\nMQIhAMp5i2WCNeNpD6n/WkqBU6kJMXPSaPZy82mm5feYHgt5AiEAkg/QnhB9fjma\n1BzRqD4Uv0pDMXIkhooe+Rrn0OwtI3ECIQDP6nxML3JOjbAS7ydFBv176uVsMJib\nr4PZozCXKuuGNg==\n-----END PRIVATE KEY-----"))

let test1024_key = parse_key(testing_key("-----BEGIN RSA TESTING KEY-----\nMIICXQIBAAKBgQCw0YNSqI9T1VFvRsIOejZ9feiKz1SgGfbe9Xq5tEzt2yJCsbyg\n+xtcuCswNhdqY5A1ZN7G60HbL4/Hh/TlLhFJ4zNHVylz9mDDx3yp4IIcK2lb566d\nfTD0B5EQ9Iqub4twLUdLKQCBfyhmJJvsEqKxm4J4QWgI+Brh/Pm3d4piPwIDAQAB\nAoGASC6fj6TkLfMNdYHLQqG9kOlPfys4fstarpZD7X+fUBJ/H/7y5DzeZLGCYAIU\n+QeAHWv6TfZIQjReW7Qy00RFJdgwFlTFRCsKXhG5x+IB+jL0Grr08KbgPPDgy4Jm\nxirRHZVtU8lGbkiZX+omDIU28EHLNWL6rFEcTWao/tERspECQQDp2G5Nw0qYWn7H\nWm9Up1zkUTnkUkCzhqtxHbeRvNmHGKE7ryGMJEk2RmgHVstQpsvuFY4lIUSZEjAc\nDUFJERhFAkEAwZH6O1ULORp8sHKDdidyleYcZU8L7y9Y3OXJYqELfddfBgFUZeVQ\nduRmJj7ryu0g0uurOTE+i8VnMg/ostxiswJBAOc64Dd8uLJWKa6uug+XPr91oi0n\nOFtM+xHrNK2jc+WmcSg3UJDnAI3uqMc5B+pERLq0Dc6hStehqHjUko3RnZECQEGZ\neRYWciE+Cre5dzfZkomeXE0xBrhecV0bOq6EKWLSVE+yr6mAl05ThRK9DCfPSOpy\nF6rgN3QiyCA9J/1FluUCQQC5nX+PTU1FXx+6Ri2ZCi6EjEKMHr7gHcABhMinZYOt\nN59pra9UdVQw9jxCU9G7eMyb0jJkNACAuEwakX3gi27b\n-----END RSA TESTING KEY-----"))

let test2048_key_pem = testing_key("-----BEGIN TESTING KEY-----\nMIIEvQIBADANBgkqhkiG9w0BAQEFAASCBKcwggSjAgEAAoIBAQDNoyFUYeDuqw+k\niyv47iBy/udbWmQdpbUZ8JobHv8uQrvL7sQN6l83teHgNJsXqtiLF3MC+K+XI6Dq\nhxUWfQwLip8WEnv7Jx/+53S8yp/CS4Jw86Q1bQHbZjFDpcoqSuwAxlegw18HNZCY\nfpipYnA1lYCm+MTjtgXJQbjA0dwUGCf4BDMqt+76Jk3XZF5975rftbkGoT9eu8Jt\nXs5F5Xkwd8q3fkQz+fpLW4u9jrfFyQ61RRFkYrCjlhtGjYIzBHGgQM4n/sNXhiy5\nh0tA7Xa6NyYrN/OXe/Y1K8Rz/tzlvbMoxgZgtBuKo1N3m8ckFi7hUVK2eNv7GoAb\nteTTPrg/AgMBAAECggEAAnfsVpmsL3R0Bh4gXRpPeM63H6e1a8B8kyVwiO9o0cXX\ngKp9+P39izfB0Kt6lyCj/Wg+wOQT7rg5qy1yIw7fBHGmcjquxh3uN0s3YZ+Vcym6\nSAY5f0vh/OyJN9r3Uv8+Pc4jtb7So7QDzdWeZurssBmUB0avAMRdGNFGP5SyILcz\nl3Q59hTxQ4czRHKjZ06L1/sA+tFVbO1j39FN8nMOU/ovLF4lAmZTkQ6AP6n6XPHP\nB8Nq7jSYz6RDO200jzp6UsdrnjjkJRbzOxN/fn+ckCP+WYuq+y/d05ET9PdVa4qI\nJyr80D9QgHmfztcecvYwoskGnkb2F4Tmp0WnAj/xVQKBgQD4TrMLyyHdbAr5hoSi\np+r7qBQxnHxPe2FKO7aqagi4iPEHauEDgwPIcsOYota1ACiSs3BaESdJAClbqPYd\nHDI4c2DZ6opux6WYkSju+tVXYW6qarR3fzrP3fUCdz2c2NfruWOqq8YmjzAhTNPm\nYzvtzTdwheNYV0Vi71t1SfZmfQKBgQDUAgSUcrgXdGDnSbaNe6KwjY5oZWOQfZe2\nDUhqfN/JRFZj+EMfIIh6OQXnZqkp0FeRdfRAFl8Yz8ESHEs4j+TikLJEeOdfmYLS\nTWxlMPDTUGbUvSf4g358NJ8TlfYA7dYpSTNPXMRSLtsz1palmaDBTE/V2xKtTH6p\nVglRNRUKawKBgCPqBh2TkN9czC2RFkgMb4FcqycN0jEQ0F6TSnVVhtNiAzKmc8s1\nPOvWJZJDIzjkv/mP+JUeXAdD/bdjNc26EU126rA6KzGgsMPjYv9FymusDPybGGUc\nQt5j5RcpNgEkn/5ZPyAlXjCfjz+RxChTfAyGHRmqU9qoLMIFir3pJ7llAoGBAMNH\nsIxENwlzqyafoUUlEq/pU7kZWuJmrO2FwqRDraYoCiM/NCRhxRQ/ng6NY1gejepw\nabD2alXiV4alBSxubne6rFmhvA00y2mG40c6Ezmxn2ZpbX3dMQ6bMcPKp7QnXtLc\nmCSL4FGK02ImUNDsd0RVVFw51DRId4rmsuJYMK9NAoGAKlYdc4784ixTD2ZICIOC\nZWPxPAyQUEA7EkuUhAX1bVNG6UJTYA8kmGcUCG4jPTgWzi00IyUUr8jK7efyU/zs\nqiJuVs1bia+flYIQpysMl1VzZh8gW1nkB4SVPm5l2wBvVJDIr9Mc6rueC/oVNkh2\nfLVGuFoTVIu2bF0cWAjNNMg=\n-----END TESTING KEY-----")

let mutable test2048_key = parse_key(test2048_key_pem)

let test2048_key_only_d = &PrivateKey { public_key: test2048_key.public_key, d: test2048_key.d }

let test2048_key_without_precomputed = &PrivateKey { public_key: test2048_key.public_key, d: test2048_key.d, primes: test2048_key.primes }

// test2048_key_with_precomputed is different from test2048Key because it includes
// only the public precomputed values, and not the fips140/rsa.PrivateKey.
let test2048_key_with_precomputed = &PrivateKey {
    public_key: test2048_key.public_key,
    d: test2048_key.d,
    primes: test2048_key.primes,
    precomputed: PrecomputedValues { dp: test2048_key.precomputed.dp, dq: test2048_key.precomputed.dq, qinv: test2048_key.precomputed.qinv },
}

let test3072_key = parse_key(testing_key("-----BEGIN TESTING KEY-----\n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\n8h02sdAMB9Yc2A4EgzOySWoD\n-----END TESTING KEY-----"))

let test4096_key = parse_key(testing_key("-----BEGIN TESTING KEY-----\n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\nAxreud3rJ0rekUp6rI1joG717Wls\n-----END TESTING KEY-----"))

export function benchmark_decrypt_pkcs1v15(mutable b: &testing::B) {
    b.run("2048", function(b: &testing::B) {
        benchmark_decrypt_pkcs1v15_inner(b, test2048_key)
    })
    b.run("3072", function(b: &testing::B) {
        benchmark_decrypt_pkcs1v15_inner(b, test3072_key)
    })
    b.run("4096", function(b: &testing::B) {
        benchmark_decrypt_pkcs1v15_inner(b, test4096_key)
    })
}

function benchmark_decrypt_pkcs1v15_inner(mutable b: &testing::B, mutable k: &PrivateKey) {
    let r = bufio::new_reader_size(rand::reader, 1 << 15)
    let m = "Hello Gophers" as [byte]
    let (c, err) = encrypt_pkcs1v15(r, &k.public_key, m)
    if err != nil {
        b.common.fatal(err)
    }
    b.reset_timer()
    let mutable sink: byte = 0
    {
        let mutable i = 0
        while i < b.n {
            let (p, err) = decrypt_pkcs1v15(r, k, c)
            if err != nil {
                b.common.fatal(err)
            }
            if not bytes::equal(p, m) {
                b.common.fatalf("unexpected output: %q", p)
            }
            sink ^= p[0]
            i += 1
        }
    }
}

export function benchmark_encrypt_pkcs1v15(mutable b: &testing::B) {
    b.run("2048", function(mutable b: &testing::B) {
        let r = bufio::new_reader_size(rand::reader, 1 << 15)
        let m = "Hello Gophers" as [byte]
        let mutable sink: byte = 0
        {
            let mutable i = 0
            while i < b.n {
                let (c, err) = encrypt_pkcs1v15(r, &test2048_key.public_key, m)
                if err != nil {
                    b.common.fatal(err)
                }
                sink ^= c[0]
                i += 1
            }
        }
    })
}

export function benchmark_decrypt_oaep(mutable b: &testing::B) {
    b.run("2048", function(mutable b: &testing::B) {
        let r = bufio::new_reader_size(rand::reader, 1 << 15)
        let m = "Hello Gophers" as [byte]
        let (c, err) = encrypt_oaep(sha256::new(), r, &test2048_key.public_key, m, nil)
        if err != nil {
            b.common.fatal(err)
        }
        b.reset_timer()
        let mutable sink: byte = 0
        {
            let mutable i = 0
            while i < b.n {
                let (p, err) = decrypt_oaep(sha256::new(), r, test2048_key, c, nil)
                if err != nil {
                    b.common.fatal(err)
                }
                if not bytes::equal(p, m) {
                    b.common.fatalf("unexpected output: %q", p)
                }
                sink ^= p[0]
                i += 1
            }
        }
    })
}

export function benchmark_encrypt_oaep(mutable b: &testing::B) {
    b.run("2048", function(mutable b: &testing::B) {
        let r = bufio::new_reader_size(rand::reader, 1 << 15)
        let m = "Hello Gophers" as [byte]
        let mutable sink: byte = 0
        {
            let mutable i = 0
            while i < b.n {
                let (c, err) = encrypt_oaep(sha256::new(), r, &test2048_key.public_key, m, nil)
                if err != nil {
                    b.common.fatal(err)
                }
                sink ^= c[0]
                i += 1
            }
        }
    })
}

export function benchmark_sign_pkcs1v15(mutable b: &testing::B) {
    b.run("2048", function(b: &testing::B) {
        benchmark_sign_pkcs1v15_inner(b, test2048_key)
    })
    b.run("2048/noprecomp/OnlyD", function(b: &testing::B) {
        benchmark_sign_pkcs1v15_inner(b, test2048_key_only_d)
    })
    b.run("2048/noprecomp/Primes", function(b: &testing::B) {
        benchmark_sign_pkcs1v15_inner(b, test2048_key_without_precomputed)
    })
    b.run("2048/noprecomp/AllValues", function(b: &testing::B) {
        benchmark_sign_pkcs1v15_inner(b, test2048_key_with_precomputed)
    })
}

function benchmark_sign_pkcs1v15_inner(mutable b: &testing::B, k: &PrivateKey) {
    let hashed = sha256::sum256("testing" as [byte])
    let mutable sink: byte = 0
    b.reset_timer()
    {
        let mutable i = 0
        while i < b.n {
            let (s, err) = sign_pkcs1v15(rand::reader, k, crypto::SHA256, hashed[..])
            if err != nil {
                b.common.fatal(err)
            }
            sink ^= s[0]
            i += 1
        }
    }
}

export function benchmark_verify_pkcs1v15(mutable b: &testing::B) {
    b.run("2048", function(mutable b: &testing::B) {
        let hashed = sha256::sum256("testing" as [byte])
        let (s, err) = sign_pkcs1v15(rand::reader, test2048_key, crypto::SHA256, hashed[..])
        if err != nil {
            b.common.fatal(err)
        }
        b.reset_timer()
        {
            let mutable i = 0
            while i < b.n {
                let err = verify_pkcs1v15(&test2048_key.public_key, crypto::SHA256, hashed[..], s)
                if err != nil {
                    b.common.fatal(err)
                }
                i += 1
            }
        }
    })
}

export function benchmark_sign_pss(mutable b: &testing::B) {
    b.run("2048", function(mutable b: &testing::B) {
        let hashed = sha256::sum256("testing" as [byte])
        let mutable sink: byte = 0
        b.reset_timer()
        {
            let mutable i = 0
            while i < b.n {
                let (s, err) = sign_pss(rand::reader, test2048_key, crypto::SHA256, hashed[..], nil)
                if err != nil {
                    b.common.fatal(err)
                }
                sink ^= s[0]
                i += 1
            }
        }
    })
}

export function benchmark_verify_pss(mutable b: &testing::B) {
    b.run("2048", function(mutable b: &testing::B) {
        let hashed = sha256::sum256("testing" as [byte])
        let (s, err) = sign_pss(rand::reader, test2048_key, crypto::SHA256, hashed[..], nil)
        if err != nil {
            b.common.fatal(err)
        }
        b.reset_timer()
        {
            let mutable i = 0
            while i < b.n {
                let err = verify_pss(&test2048_key.public_key, crypto::SHA256, hashed[..], s, nil)
                if err != nil {
                    b.common.fatal(err)
                }
                i += 1
            }
        }
    })
}

export function benchmark_parse_pkcs8_private_key(mutable b: &testing::B) {
    b.run("2048", function(mutable b: &testing::B) {
        let (p, _) = pem::decode(test2048_key_pem as [byte])
        b.reset_timer()
        {
            let mutable i = 0
            while i < b.n {
                {
                    let (_, err) = x509::parse_pkcs8_private_key(p.bytes)
                    if err != nil {
                        b.common.fatal(err)
                    }
                }
                i += 1
            }
        }
    })
}

export function benchmark_generate_key(mutable b: &testing::B) {
    cryptotest::must_minimum_fips140_module_version(b, "v1.28.0")
    b.run("2048", function(mutable b: &testing::B) {
        b.common.setenv("GODEBUG", "cryptocustomrand=1")
        let (primes, err) = os::read_file("testdata/keygen2048.txt")
        if err != nil {
            b.common.fatal(err)
        }
        while b.loop() {
            let r = benchmark_prime_reader(primes as string)
            {
                let (_, err) = generate_key(r, 2048)
                if err != nil {
                    b.common.fatal(err)
                }
            }
        }
    })
    b.run("3072", function(mutable b: &testing::B) {
        b.common.setenv("GODEBUG", "cryptocustomrand=1")
        let (primes, err) = os::read_file("testdata/keygen3072.txt")
        if err != nil {
            b.common.fatal(err)
        }
        while b.loop() {
            let r = benchmark_prime_reader(primes as string)
            {
                let (_, err) = generate_key(r, 3072)
                if err != nil {
                    b.common.fatal(err)
                }
            }
        }
    })
    b.run("4096", function(mutable b: &testing::B) {
        b.common.setenv("GODEBUG", "cryptocustomrand=1")
        let (primes, err) = os::read_file("testdata/keygen4096.txt")
        if err != nil {
            b.common.fatal(err)
        }
        while b.loop() {
            let r = benchmark_prime_reader(primes as string)
            {
                let (_, err) = generate_key(r, 4096)
                if err != nil {
                    b.common.fatal(err)
                }
            }
        }
    })
}

// benchmark_prime_reader feeds prime candidates from a text file,
// one per line in hex, to GenerateKey.
function benchmark_prime_reader(mutable primes: string) -> io::Reader {
    return &KeyGenTestReader { next: function(p: [byte]) -> Error {
        let mutable line: string = ""
        while line == "" or line[0] == '#' {
            let mutable ok: boolean = false
            (line, primes, ok) = strings::cut(primes, "\n")
            if not ok {
                return io::eof
            }
        }
        let (b, err) = hex::decode_string(line)
        if err != nil {
            return err
        }
        if p.length() != b.length() {
            return fmt::errorf("unexpected read length: %d", p.length())
        }
        p.copy_from(b)
        return nil
    } }
}

struct TestEncryptOAEPMessage {
    in: [byte],
    seed: [byte],
    out: [byte],
}

struct TestEncryptOAEPStruct {
    modulus: string,
    e: integer,
    d: string,
    msgs: [TestEncryptOAEPMessage],
}

export function test_encrypt_oaep(mutable t: &testing::T) {
    let sha1 = sha1::new()
    let mutable n = &big::Int {}
    for (i, test) in test_encrypt_oaep_data {
        n.set_string(test.modulus, 16)
        let mutable public = PublicKey { n: n, e: test.e }
        for (j, message) in test.msgs {
            let random_source = bytes::new_reader(message.seed)
            let (out, err) = encrypt_oaep(sha1, random_source, &public, message.in, nil)
            if err != nil {
                t.common.errorf("#%d,%d error: %s", i, j, err)
            }
            if not bytes::equal(out, message.out) {
                t.common.errorf("#%d,%d bad result: %x (want %x)", i, j, out, message.out)
            }
        }
    }
}

export function test_decrypt_oaep(mutable t: &testing::T) {
    let random = rand::reader
    let sha1 = sha1::new()
    let mutable n = &big::Int {}
    let mutable d = &big::Int {}
    for (i, test) in test_encrypt_oaep_data {
        n.set_string(test.modulus, 16)
        d.set_string(test.d, 16)
        let mutable private = &PrivateKey {}
        private.public_key = PublicKey { n: n, e: test.e }
        private.d = d
        for (j, message) in test.msgs {
            let (mutable out, mutable err) = decrypt_oaep(sha1, nil, private, message.out, nil)
            if err != nil {
                t.common.errorf("#%d,%d error: %s", i, j, err)
            } else if not bytes::equal(out, message.in) {
                t.common.errorf("#%d,%d bad result: %#v (want %#v)", i, j, out, message.in)
            }
            (out, err) = decrypt_oaep(sha1, random, private, message.out, nil)
            if err != nil {
                t.common.errorf("#%d,%d (blind) error: %s", i, j, err)
            } else if not bytes::equal(out, message.in) {
                t.common.errorf("#%d,%d (blind) bad result: %#v (want %#v)", i, j, out, message.in)
            }
        }
        if testing::short() {
            break
        }
    }
}

export function test2_decrypt_oaep(mutable t: &testing::T) {
    let random = rand::reader
    let msg: [byte] = [
        0xed, 0x36, 0x90, 0x8d, 0xbe, 0xfc, 0x35, 0x40, 0x70, 0x4f, 0xf5, 0x9d, 0x6e, 0xc2, 0xeb,
        0xf5, 0x27, 0xae, 0x65, 0xb0, 0x59, 0x29, 0x45, 0x25, 0x8c, 0xc1, 0x91, 0x22
    ]
    let in: [byte] = [
        0x72, 0x26, 0x84, 0xc9, 0xcf, 0xd6, 0xa8, 0x96, 0x04, 0x3e, 0x34, 0x07, 0x2c, 0x4f, 0xe6,
        0x52, 0xbe, 0x46, 0x3c, 0xcf, 0x79, 0x21, 0x09, 0x64, 0xe7, 0x33, 0x66, 0x9b, 0xf8, 0x14,
        0x22, 0x43, 0xfe, 0x8e, 0x52, 0x8b, 0xe0, 0x5f, 0x98, 0xef, 0x54, 0xac, 0x6b, 0xc6, 0x26,
        0xac, 0x5b, 0x1b, 0x4b, 0x7d, 0x2e, 0xd7, 0x69, 0x28, 0x5a, 0x2f, 0x4a, 0x95, 0x89, 0x6c,
        0xc7, 0x53, 0x95, 0xc7, 0xd2, 0x89, 0x04, 0x6f, 0x94, 0x74, 0x9b, 0x09, 0x0d, 0xf4, 0x61,
        0x2e, 0xab, 0x48, 0x57, 0x4a, 0xbf, 0x95, 0xcb, 0xff, 0x15, 0xe2, 0xa0, 0x66, 0x58, 0xf7,
        0x46, 0xf8, 0xc7, 0x0b, 0xb5, 0x1e, 0xa7, 0xba, 0x36, 0xce, 0xdd, 0x36, 0x41, 0x98, 0x6e,
        0x10, 0xf9, 0x3b, 0x70, 0xbb, 0xa1, 0xda, 0x00, 0x40, 0xd5, 0xa5, 0x3f, 0x87, 0x64, 0x32,
        0x7c, 0xbc, 0x50, 0x52, 0x0e, 0x4f, 0x21, 0xbd
    ]
    let mutable n = &big::Int {}
    let mutable d = &big::Int {}
    n.set_string(test_encrypt_oaep_data[0].modulus, 16)
    d.set_string(test_encrypt_oaep_data[0].d, 16)
    let mutable priv = &PrivateKey {}
    priv.public_key = PublicKey { n: n, e: test_encrypt_oaep_data[0].e }
    priv.d = d
    let sha1 = crypto::SHA1
    let sha256 = crypto::SHA256
    let (out, err) = priv.decrypt(random, in, &OAEPOptions { mgf_hash: sha1, hash: sha256 })
    if err != nil {
        t.common.errorf("error: %s", err)
    } else if not bytes::equal(out, msg) {
        t.common.errorf("bad result %#v (want %#v)", out, msg)
    }
}

export function test_encrypt_decrypt_oaep(mutable t: &testing::T) {
    let sha256 = sha256::new()
    let mutable n = &big::Int {}
    let mutable d = &big::Int {}
    for (i, test) in test_encrypt_oaep_data {
        n.set_string(test.modulus, 16)
        d.set_string(test.d, 16)
        let mutable priv = &PrivateKey {}
        priv.public_key = PublicKey { n: n, e: test.e }
        priv.d = d
        for (j, message) in test.msgs {
            let label = fmt::sprintf("hi#%d", j) as [byte]
            let (mutable enc, mutable err) = encrypt_oaep(sha256, rand::reader, &priv.public_key, message.in, label)
            if err != nil {
                t.common.errorf("#%d,%d: EncryptOAEP: %v", i, j, err)
                continue
            }
            let mutable dec: [byte] = nil
            (dec, err) = decrypt_oaep(sha256, rand::reader, priv, enc, label)
            if err != nil {
                t.common.errorf("#%d,%d: DecryptOAEP: %v", i, j, err)
                continue
            }
            if not bytes::equal(dec, message.in) {
                t.common.errorf("#%d,%d: round trip %q -> %q", i, j, message.in, dec)
            }
            (enc, err) = encrypt_oaep_with_options(rand::reader, &priv.public_key, message.in, &OAEPOptions { hash: crypto::SHA256, mgf_hash: crypto::SHA1, label: label })
            if err != nil {
                t.common.errorf("#%d,%d: EncryptOAEP with different MGFHash: %v", i, j, err)
                continue
            }
            (dec, err) = priv.decrypt(rand::reader, enc, &OAEPOptions { hash: crypto::SHA256, mgf_hash: crypto::SHA1, label: label })
            if err != nil {
                t.common.errorf("#%d,%d: DecryptOAEP with different MGFHash: %v", i, j, err)
                continue
            }
            if not bytes::equal(dec, message.in) {
                t.common.errorf("#%d,%d: round trip with different MGFHash %q -> %q", i, j, message.in, dec)
            }
            (enc, err) = encrypt_oaep_with_options(rand::reader, &priv.public_key, message.in, &OAEPOptions { hash: crypto::SHA256, label: label })
            if err != nil {
                t.common.errorf("#%d,%d: EncryptOAEP with zero MGFHash: %v", i, j, err)
                continue
            }
            (dec, err) = decrypt_oaep(sha256, rand::reader, priv, enc, label)
            if err != nil {
                t.common.errorf("#%d,%d: DecryptOAEP with zero MGFHash: %v", i, j, err)
                continue
            }
            if not bytes::equal(dec, message.in) {
                t.common.errorf("#%d,%d: round trip with zero MGFHash %q -> %q", i, j, message.in, dec)
            }
        }
    }
}

// test_encrypt_oaep_data contains a subset of the vectors from RSA's "Test vectors for RSA-OAEP".
let test_encrypt_oaep_data: [TestEncryptOAEPStruct] = [TestEncryptOAEPStruct {
    modulus: "a8b3b284af8eb50b387034a860f146c4919f318763cd6c5598c8ae4811a1e0abc4c7e0b082d693a5e7fced675cf4668512772c0cbc64a742c6c630f533c8cc72f62ae833c40bf25842e984bb78bdbf97c0107d55bdb662f5c4e0fab9845cb5148ef7392dd3aaff93ae1e6b667bb3d4247616d4f5ba10d4cfd226de88d39f16fb",
    e: 65537,
    d: "53339cfdb79fc8466a655c7316aca85c55fd8f6dd898fdaf119517ef4f52e8fd8e258df93fee180fa0e4ab29693cd83b152a553d4ac4d1812b8b9fa5af0e7f55fe7304df41570926f3311f15c4d65a732c483116ee3d3d2d0af3549ad9bf7cbfb78ad884f84d5beb04724dc7369b31def37d0cf539e9cfcdd3de653729ead5d1",
    msgs: [TestEncryptOAEPMessage { in: [
        0x66, 0x28, 0x19, 0x4e, 0x12, 0x07, 0x3d, 0xb0, 0x3b, 0xa9, 0x4c, 0xda, 0x9e, 0xf9, 0x53,
        0x23, 0x97, 0xd5, 0x0d, 0xba, 0x79, 0xb9, 0x87, 0x00, 0x4a, 0xfe, 0xfe, 0x34
    ], seed: [
        0x18, 0xb7, 0x76, 0xea, 0x21, 0x06, 0x9d, 0x69, 0x77, 0x6a, 0x33, 0xe9, 0x6b, 0xad, 0x48,
        0xe1, 0xdd, 0xa0, 0xa5, 0xef
    ], out: [
        0x35, 0x4f, 0xe6, 0x7b, 0x4a, 0x12, 0x6d, 0x5d, 0x35, 0xfe, 0x36, 0xc7, 0x77, 0x79, 0x1a,
        0x3f, 0x7b, 0xa1, 0x3d, 0xef, 0x48, 0x4e, 0x2d, 0x39, 0x08, 0xaf, 0xf7, 0x22, 0xfa, 0xd4,
        0x68, 0xfb, 0x21, 0x69, 0x6d, 0xe9, 0x5d, 0x0b, 0xe9, 0x11, 0xc2, 0xd3, 0x17, 0x4f, 0x8a,
        0xfc, 0xc2, 0x01, 0x03, 0x5f, 0x7b, 0x6d, 0x8e, 0x69, 0x40, 0x2d, 0xe5, 0x45, 0x16, 0x18,
        0xc2, 0x1a, 0x53, 0x5f, 0xa9, 0xd7, 0xbf, 0xc5, 0xb8, 0xdd, 0x9f, 0xc2, 0x43, 0xf8, 0xcf,
        0x92, 0x7d, 0xb3, 0x13, 0x22, 0xd6, 0xe8, 0x81, 0xea, 0xa9, 0x1a, 0x99, 0x61, 0x70, 0xe6,
        0x57, 0xa0, 0x5a, 0x26, 0x64, 0x26, 0xd9, 0x8c, 0x88, 0x00, 0x3f, 0x84, 0x77, 0xc1, 0x22,
        0x70, 0x94, 0xa0, 0xd9, 0xfa, 0x1e, 0x8c, 0x40, 0x24, 0x30, 0x9c, 0xe1, 0xec, 0xcc, 0xb5,
        0x21, 0x00, 0x35, 0xd4, 0x7a, 0xc7, 0x2e, 0x8a
    ] }, TestEncryptOAEPMessage { in: [
        0x75, 0x0c, 0x40, 0x47, 0xf5, 0x47, 0xe8, 0xe4, 0x14, 0x11, 0x85, 0x65, 0x23, 0x29, 0x8a,
        0xc9, 0xba, 0xe2, 0x45, 0xef, 0xaf, 0x13, 0x97, 0xfb, 0xe5, 0x6f, 0x9d, 0xd5
    ], seed: [
        0x0c, 0xc7, 0x42, 0xce, 0x4a, 0x9b, 0x7f, 0x32, 0xf9, 0x51, 0xbc, 0xb2, 0x51, 0xef, 0xd9,
        0x25, 0xfe, 0x4f, 0xe3, 0x5f
    ], out: [
        0x64, 0x0d, 0xb1, 0xac, 0xc5, 0x8e, 0x05, 0x68, 0xfe, 0x54, 0x07, 0xe5, 0xf9, 0xb7, 0x01,
        0xdf, 0xf8, 0xc3, 0xc9, 0x1e, 0x71, 0x6c, 0x53, 0x6f, 0xc7, 0xfc, 0xec, 0x6c, 0xb5, 0xb7,
        0x1c, 0x11, 0x65, 0x98, 0x8d, 0x4a, 0x27, 0x9e, 0x15, 0x77, 0xd7, 0x30, 0xfc, 0x7a, 0x29,
        0x93, 0x2e, 0x3f, 0x00, 0xc8, 0x15, 0x15, 0x23, 0x6d, 0x8d, 0x8e, 0x31, 0x01, 0x7a, 0x7a,
        0x09, 0xdf, 0x43, 0x52, 0xd9, 0x04, 0xcd, 0xeb, 0x79, 0xaa, 0x58, 0x3a, 0xdc, 0xc3, 0x1e,
        0xa6, 0x98, 0xa4, 0xc0, 0x52, 0x83, 0xda, 0xba, 0x90, 0x89, 0xbe, 0x54, 0x91, 0xf6, 0x7c,
        0x1a, 0x4e, 0xe4, 0x8d, 0xc7, 0x4b, 0xbb, 0xe6, 0x64, 0x3a, 0xef, 0x84, 0x66, 0x79, 0xb4,
        0xcb, 0x39, 0x5a, 0x35, 0x2d, 0x5e, 0xd1, 0x15, 0x91, 0x2d, 0xf6, 0x96, 0xff, 0xe0, 0x70,
        0x29, 0x32, 0x94, 0x6d, 0x71, 0x49, 0x2b, 0x44
    ] }, TestEncryptOAEPMessage { in: [
        0xd9, 0x4a, 0xe0, 0x83, 0x2e, 0x64, 0x45, 0xce, 0x42, 0x33, 0x1c, 0xb0, 0x6d, 0x53, 0x1a,
        0x82, 0xb1, 0xdb, 0x4b, 0xaa, 0xd3, 0x0f, 0x74, 0x6d, 0xc9, 0x16, 0xdf, 0x24, 0xd4, 0xe3,
        0xc2, 0x45, 0x1f, 0xff, 0x59, 0xa6, 0x42, 0x3e, 0xb0, 0xe1, 0xd0, 0x2d, 0x4f, 0xe6, 0x46,
        0xcf, 0x69, 0x9d, 0xfd, 0x81, 0x8c, 0x6e, 0x97, 0xb0, 0x51
    ], seed: [
        0x25, 0x14, 0xdf, 0x46, 0x95, 0x75, 0x5a, 0x67, 0xb2, 0x88, 0xea, 0xf4, 0x90, 0x5c, 0x36,
        0xee, 0xc6, 0x6f, 0xd2, 0xfd
    ], out: [
        0x42, 0x37, 0x36, 0xed, 0x03, 0x5f, 0x60, 0x26, 0xaf, 0x27, 0x6c, 0x35, 0xc0, 0xb3, 0x74,
        0x1b, 0x36, 0x5e, 0x5f, 0x76, 0xca, 0x09, 0x1b, 0x4e, 0x8c, 0x29, 0xe2, 0xf0, 0xbe, 0xfe,
        0xe6, 0x03, 0x59, 0x5a, 0xa8, 0x32, 0x2d, 0x60, 0x2d, 0x2e, 0x62, 0x5e, 0x95, 0xeb, 0x81,
        0xb2, 0xf1, 0xc9, 0x72, 0x4e, 0x82, 0x2e, 0xca, 0x76, 0xdb, 0x86, 0x18, 0xcf, 0x09, 0xc5,
        0x34, 0x35, 0x03, 0xa4, 0x36, 0x08, 0x35, 0xb5, 0x90, 0x3b, 0xc6, 0x37, 0xe3, 0x87, 0x9f,
        0xb0, 0x5e, 0x0e, 0xf3, 0x26, 0x85, 0xd5, 0xae, 0xc5, 0x06, 0x7c, 0xd7, 0xcc, 0x96, 0xfe,
        0x4b, 0x26, 0x70, 0xb6, 0xea, 0xc3, 0x06, 0x6b, 0x1f, 0xcf, 0x56, 0x86, 0xb6, 0x85, 0x89,
        0xaa, 0xfb, 0x7d, 0x62, 0x9b, 0x02, 0xd8, 0xf8, 0x62, 0x5c, 0xa3, 0x83, 0x36, 0x24, 0xd4,
        0x80, 0x0f, 0xb0, 0x81, 0xb1, 0xcf, 0x94, 0xeb
    ] }],
}, TestEncryptOAEPStruct {
    modulus: "ae45ed5601cec6b8cc05f803935c674ddbe0d75c4c09fd7951fc6b0caec313a8df39970c518bffba5ed68f3f0d7f22a4029d413f1ae07e4ebe9e4177ce23e7f5404b569e4ee1bdcf3c1fb03ef113802d4f855eb9b5134b5a7c8085adcae6fa2fa1417ec3763be171b0c62b760ede23c12ad92b980884c641f5a8fac26bdad4a03381a22fe1b754885094c82506d4019a535a286afeb271bb9ba592de18dcf600c2aeeae56e02f7cf79fc14cf3bdc7cd84febbbf950ca90304b2219a7aa063aefa2c3c1980e560cd64afe779585b6107657b957857efde6010988ab7de417fc88d8f384c4e6e72c3f943e0c31c0c4a5cc36f879d8a3ac9d7d59860eaada6b83bb",
    e: 65537,
    d: "056b04216fe5f354ac77250a4b6b0c8525a85c59b0bd80c56450a22d5f438e596a333aa875e291dd43f48cb88b9d5fc0d499f9fcd1c397f9afc070cd9e398c8d19e61db7c7410a6b2675dfbf5d345b804d201add502d5ce2dfcb091ce9997bbebe57306f383e4d588103f036f7e85d1934d152a323e4a8db451d6f4a5b1b0f102cc150e02feee2b88dea4ad4c1baccb24d84072d14e1d24a6771f7408ee30564fb86d4393a34bcf0b788501d193303f13a2284b001f0f649eaf79328d4ac5c430ab4414920a9460ed1b7bc40ec653e876d09abc509ae45b525190116a0c26101848298509c1c3bf3a483e7274054e15e97075036e989f60932807b5257751e79",
    msgs: [TestEncryptOAEPMessage { in: [
        0x8b, 0xba, 0x6b, 0xf8, 0x2a, 0x6c, 0x0f, 0x86, 0xd5, 0xf1, 0x75, 0x6e, 0x97, 0x95, 0x68,
        0x70, 0xb0, 0x89, 0x53, 0xb0, 0x6b, 0x4e, 0xb2, 0x05, 0xbc, 0x16, 0x94, 0xee
    ], seed: [
        0x47, 0xe1, 0xab, 0x71, 0x19, 0xfe, 0xe5, 0x6c, 0x95, 0xee, 0x5e, 0xaa, 0xd8, 0x6f, 0x40,
        0xd0, 0xaa, 0x63, 0xbd, 0x33
    ], out: [
        0x53, 0xea, 0x5d, 0xc0, 0x8c, 0xd2, 0x60, 0xfb, 0x3b, 0x85, 0x85, 0x67, 0x28, 0x7f, 0xa9,
        0x15, 0x52, 0xc3, 0x0b, 0x2f, 0xeb, 0xfb, 0xa2, 0x13, 0xf0, 0xae, 0x87, 0x70, 0x2d, 0x06,
        0x8d, 0x19, 0xba, 0xb0, 0x7f, 0xe5, 0x74, 0x52, 0x3d, 0xfb, 0x42, 0x13, 0x9d, 0x68, 0xc3,
        0xc5, 0xaf, 0xee, 0xe0, 0xbf, 0xe4, 0xcb, 0x79, 0x69, 0xcb, 0xf3, 0x82, 0xb8, 0x04, 0xd6,
        0xe6, 0x13, 0x96, 0x14, 0x4e, 0x2d, 0x0e, 0x60, 0x74, 0x1f, 0x89, 0x93, 0xc3, 0x01, 0x4b,
        0x58, 0xb9, 0xb1, 0x95, 0x7a, 0x8b, 0xab, 0xcd, 0x23, 0xaf, 0x85, 0x4f, 0x4c, 0x35, 0x6f,
        0xb1, 0x66, 0x2a, 0xa7, 0x2b, 0xfc, 0xc7, 0xe5, 0x86, 0x55, 0x9d, 0xc4, 0x28, 0x0d, 0x16,
        0x0c, 0x12, 0x67, 0x85, 0xa7, 0x23, 0xeb, 0xee, 0xbe, 0xff, 0x71, 0xf1, 0x15, 0x94, 0x44,
        0x0a, 0xae, 0xf8, 0x7d, 0x10, 0x79, 0x3a, 0x87, 0x74, 0xa2, 0x39, 0xd4, 0xa0, 0x4c, 0x87,
        0xfe, 0x14, 0x67, 0xb9, 0xda, 0xf8, 0x52, 0x08, 0xec, 0x6c, 0x72, 0x55, 0x79, 0x4a, 0x96,
        0xcc, 0x29, 0x14, 0x2f, 0x9a, 0x8b, 0xd4, 0x18, 0xe3, 0xc1, 0xfd, 0x67, 0x34, 0x4b, 0x0c,
        0xd0, 0x82, 0x9d, 0xf3, 0xb2, 0xbe, 0xc6, 0x02, 0x53, 0x19, 0x62, 0x93, 0xc6, 0xb3, 0x4d,
        0x3f, 0x75, 0xd3, 0x2f, 0x21, 0x3d, 0xd4, 0x5c, 0x62, 0x73, 0xd5, 0x05, 0xad, 0xf4, 0xcc,
        0xed, 0x10, 0x57, 0xcb, 0x75, 0x8f, 0xc2, 0x6a, 0xee, 0xfa, 0x44, 0x12, 0x55, 0xed, 0x4e,
        0x64, 0xc1, 0x99, 0xee, 0x07, 0x5e, 0x7f, 0x16, 0x64, 0x61, 0x82, 0xfd, 0xb4, 0x64, 0x73,
        0x9b, 0x68, 0xab, 0x5d, 0xaf, 0xf0, 0xe6, 0x3e, 0x95, 0x52, 0x01, 0x68, 0x24, 0xf0, 0x54,
        0xbf, 0x4d, 0x3c, 0x8c, 0x90, 0xa9, 0x7b, 0xb6, 0xb6, 0x55, 0x32, 0x84, 0xeb, 0x42, 0x9f,
        0xcc
    ] }],
}]

export function test_p_smaller_than_q(mutable t: &testing::T) {
    let k = parse_key(testing_key("-----BEGIN RSA TESTING KEY-----\nMIIBOgIBAAJBAKj34GkxFhD90vcNLYLInFEX6Ppy1tPf9Cnzj4p4WGeKLs1Pt8Qu\nKUpRKfFLfRYC9AIKjbJTWit+CqvjWYzvQwECAwEAAQJAIJLixBy2qpFoS4DSmoEm\no3qGy0t6z09AIJtH+5OeRV1be+N4cDYJKffGzDa88vQENZiRm0GRq6a+HPGQMd2k\nTQIhAKMSvzIBnni7ot/OSie2TmJLY4SwTQAevXysE2RbFDYdAiEBCUEaRQnMnbp7\n9mxDXDf6AU0cN/RPBjb9qSHDcWZHGzUCIG2Es59z8ugGrDY+pxLQnwfotadxd+Uy\nv/Ow5T0q5gIJAiEAyS4RaI9YG8EWx/2w0T67ZUVAw8eOMB6BIUg0Xcu+3okCIBOs\n/5OiPgoTdSy7bcF9IGpSE8ZgGKzgYQVZeN97YE00\n-----END RSA TESTING KEY-----"))
    t.setenv("GODEBUG", "rsa1024min=0")
    if boring::ENABLED {
        t.common.skip("BoringCrypto mode returns the wrong error from SignPSS")
    }
    test_everything_inner(t, k)
}

export function test_large_size_difference(mutable t: &testing::T) {
    let k1 = parse_key(testing_key("-----BEGIN TESTING KEY-----\nMIICmAIBADANBgkqhkiG9w0BAQEFAASCAoIwggJ+AgEAAoGBAOB/V7qbbMLHZSHS\nrU3FLNQJe88wQr5asy813wqlWsCeYUn7Imxv23vDXthpkH/54+CplWDvVri24zhU\n4tHfONSEBWWKTRfQKCW+vrzf+d02rB95lVBrBDSKAUR6w1Xcx9/6ib+kQRDnMl2l\nWZzDgv8jrNPrLGipYBOLcI9/Oh3HAgMBAAECgYBr85AiAX8JIoy0+POxA/GMfIr2\nlERj+IVVXFhGbED5gjUBUn8kz/gOrClZAqgxJKVbdTcxn4KGOM64z427Y24H52zQ\nsCq7RFJ9KDd4s1hAPQImBRUYu2blqDoqxNBQBxLHVUN7vwFp2MGsHzTz7mcx7QNG\nteRbyLhCanUd3UOb4QJhAP5dyjIK1WzKBZ/jSAmjJL64bks4wEEl5eG6e2cTscCH\nRE/OSpHi57dyrxgnBkczt56hOksJFzwmgk4wEM8n/JDOXwIzvAH4w4JWhu169gCW\n8LgxCzJ71xv8+wUUouUTLwIhAOHwcdEAKyLo3K7X1nlYcUOX61yQ1GXRgIROGrsh\nNNjpAmEAuW1nu4k4QmEXLpJB7nyWic3q4T0SsatN5HrMAL1To/U3sDHDHIxbvNiG\nmcXBBuDFp4cC9rY+0OOFtDfH2SveKzW1/uX11T4iT/6Bx9cORCnEe5GNBxVOH6IQ\n34hGo1WTAiEAyCYALW1AyUQPerOpQwWeEIrb7Lw/65KTjqDB/VOFRUECYQCPcc07\nD19OB593kGklAtk1XwGt1W8OmfGIKhGMKzlYhb9MezjaX/3zpO19msSUmSNKszMX\nRpZX4LYz9Ity0nxQ3qZYN6XYNwvr7dCV0E5eS+mgbGWRrf3utdbUkZUNwYE=\n-----END TESTING KEY-----"))
    let k2 = parse_key(testing_key("-----BEGIN TESTING KEY-----\nMIICVwIBADANBgkqhkiG9w0BAQEFAASCAkEwggI9AgEAAoGBAObSD1Q4cfUURAuY\nRCCTDxv3TxK/VPJH/ees4eVkJHBkgErTXJsVb7df3Pyz8J5yVU7Y68osp1uRgJu1\nE/v61L388oUQbpDlhpCzkpx2ZBfwx891JJBNgrRu/ZEDaWfXA4fx3iUDcA83NfY+\nWWBlwwjhZG2jTQAgB0kz6fIhxODRAgMBAAECgYAJcO3i1WC25C5w1Xhy5yT68TuN\nIiGWu+JbLa97NySE6tOHRvQk0QSTUGw8thsEoo3BAthlQtKHWLmvwPl1YNtEGE14\n9gMlzoveiB10tMAJqmIaPoUWgQ2Wmzz+akYgr3zEloN+2ptVRYmboOWXGOHK4LJd\nn5h7UvQNSqZyUvqogQIhAPOfMCgE3hvt4wA9cNUg3uQgUNnjr0ITiptNmgmoaaFB\nAmEA8oxdQm/Uo1B5J2ebPj/e6mCi/wv3Ewq0CNE4Q1SiLmK1EKwyYj1pNBfrT2Vs\nO5XsuFPC5V07iSjjfbaE8Q4zuKSmhVFe9aoAn8lwuuVBufGLFW7FD8PnhDZcqWsE\nksuRAiEA7sRa5y32Hbtlmquc9VV0/nJpq1NKRmFunE1PJh4IAMECYH0Q1ZHJWkqv\n1xjzeoA5rPcLx2BdyhP+g+C8CRfmzw2+BgFH2V8ArXuYDdTNxmZfI0XUov1j+qv5\n8nvDHn+xxAekltzNnXptI49A7qjgR+jaXM47ZM+BQ6LP6S3OqfgLkQIhAKbHdb9l\ncHPGX1uUDRAU1xxtpVQ0OqXyEgqwz6y6hYRw\n-----END TESTING KEY-----"))
    if boring::ENABLED {
        t.common.skip("BoringCrypto mode returns the wrong error from SignPSS")
    }
    test_everything_inner(t, k1)
    test_everything_inner(t, k2)
}

export function test_not_precomputed(mutable t: &testing::T) {
    t.run("OnlyD", function(t: &testing::T) {
        test_everything_inner(t, test2048_key_only_d)
        let mutable k = *test2048_key_only_d
        k.precompute()
        test_everything_inner(t, &k)
    })
    t.run("Primes", function(mutable t: &testing::T) {
        test_everything_inner(t, test2048_key_without_precomputed)
        let mutable k = *test2048_key_without_precomputed
        k.precompute()
        if k.precomputed.dp == nil or k.precomputed.dq == nil or k.precomputed.qinv == nil {
            t.common.error("Precomputed values should not be nil after Precompute()")
        }
        test_everything_inner(t, &k)
    })
    t.run("AllValues", function(mutable t: &testing::T) {
        test_everything_inner(t, test2048_key_with_precomputed)
        let mutable k = *test2048_key_without_precomputed
        k.precompute()
        if k.precomputed.dp == nil or k.precomputed.dq == nil or k.precomputed.qinv == nil {
            t.common.error("Precomputed values should not be nil after Precompute()")
        }
        test_everything_inner(t, &k)
    })
}

export function test_modified_private_key(mutable t: &testing::T) {
    if test512_key.validate() != nil {
        t.common.fatal("test512Key should be valid")
    }
    t.run("PublicKey mismatch", function(t: &testing::T) {
        test_modified_private_key_inner(t, function(mutable k: &PrivateKey) {
            k.public_key = test512_key_two.public_key
        })
    })
    t.run("Precomputed mismatch", function(t: &testing::T) {
        test_modified_private_key_inner(t, function(mutable k: &PrivateKey) {
            k.precomputed = test512_key_two.precomputed
        })
    })
    t.run("D+2", function(mutable t: &testing::T) {
        if fips140::version() == "v1.0.0" {
            t.common.skip("This was fixed after v1.0.0")
        }
        test_modified_private_key_inner(t, function(mutable k: &PrivateKey) {
            k.d = (&big::Int {}).add(k.d, big::new_int(2))
        })
    })
    t.run("D=0", function(t: &testing::T) {
        test_modified_private_key_inner(t, function(mutable k: &PrivateKey) {
            k.d = &big::Int {}
        })
    })
    t.run("D is nil", function(t: &testing::T) {
        test_modified_private_key_inner(t, function(mutable k: &PrivateKey) {
            k.d = nil
        })
    })
    t.run("N+2", function(t: &testing::T) {
        test_modified_private_key_inner(t, function(mutable k: &PrivateKey) {
            k.public_key.n = (&big::Int {}).add(k.public_key.n, big::new_int(2))
        })
    })
    t.run("N=0", function(t: &testing::T) {
        test_modified_private_key_inner(t, function(mutable k: &PrivateKey) {
            k.public_key.n = &big::Int {}
        })
    })
    t.run("N is nil", function(t: &testing::T) {
        test_modified_private_key_inner(t, function(mutable k: &PrivateKey) {
            k.public_key.n = nil
        })
    })
    t.run("P+2", function(t: &testing::T) {
        test_modified_private_key_inner(t, function(mutable k: &PrivateKey) {
            k.primes[0] = (&big::Int {}).add(k.primes[0], big::new_int(2))
        })
    })
    t.run("P=0", function(t: &testing::T) {
        test_modified_private_key_inner(t, function(mutable k: &PrivateKey) {
            k.primes[0] = &big::Int {}
        })
    })
    t.run("P is nil", function(t: &testing::T) {
        test_modified_private_key_inner(t, function(mutable k: &PrivateKey) {
            k.primes[0] = nil
        })
    })
    t.run("Q+2", function(t: &testing::T) {
        test_modified_private_key_inner(t, function(mutable k: &PrivateKey) {
            k.primes[1] = (&big::Int {}).add(k.primes[1], big::new_int(2))
        })
    })
    t.run("Q=0", function(t: &testing::T) {
        test_modified_private_key_inner(t, function(mutable k: &PrivateKey) {
            k.primes[1] = &big::Int {}
        })
    })
    t.run("Q is nil", function(t: &testing::T) {
        test_modified_private_key_inner(t, function(mutable k: &PrivateKey) {
            k.primes[1] = nil
        })
    })
    t.run("E+2", function(t: &testing::T) {
        test_modified_private_key_inner(t, function(mutable k: &PrivateKey) {
            k.public_key.e += 2
        })
    })
    t.run("E=0", function(t: &testing::T) {
        test_modified_private_key_inner(t, function(mutable k: &PrivateKey) {
            k.public_key.e = 0
        })
    })
}

function test_modified_private_key_inner(mutable t: &testing::T, f: (&PrivateKey) -> unit) {
    let mutable k = &PrivateKey {}
    *k = *test512_key
    k.primes = slices::clone(k.primes)
    f(k)
    {
        let err = k.validate()
        if err == nil {
            t.common.error("Validate should have failed")
        }
    }
    k.precompute()
    {
        let err = k.validate()
        if err == nil {
            t.common.error("Validate should have failed after Precompute()")
        }
    }
}
