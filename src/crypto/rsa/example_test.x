// Copyright 2016 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/crypto/rsa/example_test.go
module rsa_test

import crypto
import crypto.aes
import crypto.cipher
import crypto.rand
import crypto.rsa
import crypto.sha256
import crypto.x509
import encoding.hex
import encoding.pem
import fmt
import os
import strings

export function example_generate_key() {
    let (private_key, mutable err) = rsa::generate_key(rand::reader, 2048)
    if err != nil {
        fmt::fprintf(os::stderr, "Error generating RSA key: %s", err)
        return
    }
    let mutable der: [byte] = nil
    (der, err) = x509::marshal_pkcs8_private_key(private_key)
    if err != nil {
        fmt::fprintf(os::stderr, "Error marshalling RSA private key: %s", err)
        return
    }
    fmt::printf("%s", pem::encode_to_memory(&pem::Block { type: "PRIVATE KEY", bytes: der }))
}

export function example_generate_key_test_key() {
    let (block, _) = pem::decode(strings::replace_all("-----BEGIN RSA TESTING KEY-----\nMIIEowIBAAKCAQEAsPnoGUOnrpiSqt4XynxA+HRP7S+BSObI6qJ7fQAVSPtRkqso\ntWxQYLEYzNEx5ZSHTGypibVsJylvCfuToDTfMul8b/CZjP2Ob0LdpYrNH6l5hvFE\n89FU1nZQF15oVLOpUgA7wGiHuEVawrGfey92UE68mOyUVXGweJIVDdxqdMoPvNNU\nl86BU02vlBiESxOuox+dWmuVV7vfYZ79Toh/LUK43YvJh+rhv4nKuF7iHjVjBd9s\nB6iDjj70HFldzOQ9r8SRI+9NirupPTkF5AKNe6kUhKJ1luB7S27ZkvB3tSTT3P59\n3VVJvnzOjaA1z6Cz+4+eRvcysqhrRgFlwI9TEwIDAQABAoIBAEEYiyDP29vCzx/+\ndS3LqnI5BjUuJhXUnc6AWX/PCgVAO+8A+gZRgvct7PtZb0sM6P9ZcLrweomlGezI\nFrL0/6xQaa8bBr/ve/a8155OgcjFo6fZEw3Dz7ra5fbSiPmu4/b/kvrg+Br1l77J\naun6uUAs1f5B9wW+vbR7tzbT/mxaUeDiBzKpe15GwcvbJtdIVMa2YErtRjc1/5B2\nBGVXyvlJv0SIlcIEMsHgnAFOp1ZgQ08aDzvilLq8XVMOahAhP1O2A3X8hKdXPyrx\nIVWE9bS9ptTo+eF6eNl+d7htpKGEZHUxinoQpWEBTv+iOoHsVunkEJ3vjLP3lyI/\nfY0NQ1ECgYEA3RBXAjgvIys2gfU3keImF8e/TprLge1I2vbWmV2j6rZCg5r/AS0u\npii5CvJ5/T5vfJPNgPBy8B/yRDs+6PJO1GmnlhOkG9JAIPkv0RBZvR0PMBtbp6nT\nY3yo1lwamBVBfY6rc0sLTzosZh2aGoLzrHNMQFMGaauORzBFpY5lU50CgYEAzPHl\nu5DI6Xgep1vr8QvCUuEesCOgJg8Yh1UqVoY/SmQh6MYAv1I9bLGwrb3WW/7kqIoD\nfj0aQV5buVZI2loMomtU9KY5SFIsPV+JuUpy7/+VE01ZQM5FdY8wiYCQiVZYju9X\nWz5LxMNoz+gT7pwlLCsC4N+R8aoBk404aF1gum8CgYAJ7VTq7Zj4TFV7Soa/T1eE\nk9y8a+kdoYk3BASpCHJ29M5R2KEA7YV9wrBklHTz8VzSTFTbKHEQ5W5csAhoL5Fo\nqoHzFFi3Qx7MHESQb9qHyolHEMNx6QdsHUn7rlEnaTTyrXh3ifQtD6C0yTmFXUIS\nCW9wKApOrnyKJ9nI0HcuZQKBgQCMtoV6e9VGX4AEfpuHvAAnMYQFgeBiYTkBKltQ\nXwozhH63uMMomUmtSG87Sz1TmrXadjAhy8gsG6I0pWaN7QgBuFnzQ/HOkwTm+qKw\nAsrZt4zeXNwsH7QXHEJCFnCmqw9QzEoZTrNtHJHpNboBuVnYcoueZEJrP8OnUG3r\nUjmopwKBgAqB2KYYMUqAOvYcBnEfLDmyZv9BTVNHbR2lKkMYqv5LlvDaBxVfilE0\n2riO4p6BaAdvzXjKeRrGNEKoHNBpOSfYCOM16NjL8hIZB1CaV3WbT5oY+jp7Mzd5\n7d56RZOE+ERK2uz/7JX9VSsM/LbH9pJibd4e8mikDS9ntciqOH/3\n-----END RSA TESTING KEY-----", "TESTING KEY", "PRIVATE KEY") as [byte])
    let (mutable test_rsa2048, _) = x509::parse_pkcs1_private_key(block.bytes)
    fmt::println("Private key bit size:", test_rsa2048.public_key.n.bit_len())
}

// RSA is able to encrypt only a very limited amount of data. In order
// to encrypt reasonable amounts of data a hybrid scheme is commonly
// used: RSA is used to encrypt a key for a symmetric primitive like
// AES-GCM.
// Before encrypting, data is “padded” by embedding it in a known
// structure. This is done for a number of reasons, but the most
// obvious is to ensure that the value is large enough that the
// exponentiation is larger than the modulus. (Otherwise it could be
// decrypted with a square-root.)
// In these designs, when using PKCS #1 v1.5, it's vitally important to
// avoid disclosing whether the received RSA message was well-formed
// (that is, whether the result of decrypting is a correctly padded
// message) because this leaks secret information.
// DecryptPKCS1v15SessionKey is designed for this situation and copies
// the decrypted, symmetric key (if well-formed) in constant-time over
// a buffer that contains a random key. Thus, if the RSA result isn't
// well-formed, the implementation uses a random key in constant time.
export function example_decrypt_pkcs1v15_session_key() {
    let key = ([byte])::with_length(32)
    {
        let (_, err) = rand::read(key)
        if err != nil {
            panic("RNG failure")
        }
    }
    let (rsa_ciphertext, _) = hex::decode_string("aabbccddeeff")
    {
        let err = rsa::decrypt_pkcs1v15_session_key(nil, rsa_private_key, rsa_ciphertext, key)
        if err != nil {
            fmt::fprintf(os::stderr, "Error from RSA decryption: %s\n", err)
            return
        }
    }
    let (block, mutable err) = aes::new_cipher(key)
    if err != nil {
        panic("aes.NewCipher failed: " + err.error())
    }
    let zero_nonce: [byte; 12] = ([byte; 12])::zero()
    let mutable aead: cipher::AEAD = nil
    (aead, err) = cipher::new_gcm(block)
    if err != nil {
        panic("cipher.NewGCM failed: " + err.error())
    }
    let (ciphertext, _) = hex::decode_string("00112233445566")
    let mutable plaintext: [byte] = nil
    (plaintext, err) = aead.open(nil, zero_nonce[..], ciphertext, nil)
    if err != nil {
        fmt::fprintf(os::stderr, "Error decrypting: %s\n", err)
        return
    }
    fmt::printf("Plaintext: %s\n", plaintext)
}

export function example_sign_pkcs1v15() {
    let message = "message to be signed" as [byte]
    let hashed = sha256::sum256(message)
    let (signature, err) = rsa::sign_pkcs1v15(nil, rsa_private_key, crypto::SHA256, hashed[..])
    if err != nil {
        fmt::fprintf(os::stderr, "Error from signing: %s\n", err)
        return
    }
    fmt::printf("Signature: %x\n", signature)
}

export function example_verify_pkcs1v15() {
    let message = "message to be signed" as [byte]
    let (signature, _) = hex::decode_string("ad2766728615cc7a746cc553916380ca7bfa4f8983b990913bc69eb0556539a350ff0f8fe65ddfd3ebe91fe1c299c2fac135bc8c61e26be44ee259f2f80c1530")
    let hashed = sha256::sum256(message)
    let err = rsa::verify_pkcs1v15(&rsa_private_key.public_key, crypto::SHA256, hashed[..], signature)
    if err != nil {
        fmt::fprintf(os::stderr, "Error from verification: %s\n", err)
        return
    }
}

export function example_encrypt_oaep() {
    let secret_message = "send reinforcements, we're going to advance" as [byte]
    let label = "orders" as [byte]
    let rng = rand::reader
    let (ciphertext, err) = rsa::encrypt_oaep(sha256::new(), rng, &test2048_key.public_key, secret_message, label)
    if err != nil {
        fmt::fprintf(os::stderr, "Error from encryption: %s\n", err)
        return
    }
    fmt::printf("Ciphertext: %x\n", ciphertext)
}

export function example_decrypt_oaep() {
    let (ciphertext, _) = hex::decode_string("4d1ee10e8f286390258c51a5e80802844c3e6358ad6690b7285218a7c7ed7fc3a4c7b950fbd04d4b0239cc060dcc7065ca6f84c1756deb71ca5685cadbb82be025e16449b905c568a19c088a1abfad54bf7ecc67a7df39943ec511091a34c0f2348d04e058fcff4d55644de3cd1d580791d4524b92f3e91695582e6e340a1c50b6c6d78e80b4e42c5b4d45e479b492de42bbd39cc642ebb80226bb5200020d501b24a37bcc2ec7f34e596b4fd6b063de4858dbf5a4e3dd18e262eda0ec2d19dbd8e890d672b63d368768360b20c0b6b8592a438fa275e5fa7f60bef0dd39673fd3989cc54d2cb80c08fcd19dacbc265ee1c6014616b0e04ea0328c2a04e73460")
    let label = "orders" as [byte]
    let (plaintext, err) = rsa::decrypt_oaep(sha256::new(), nil, test2048_key, ciphertext, label)
    if err != nil {
        fmt::fprintf(os::stderr, "Error from decryption: %s\n", err)
        return
    }
    fmt::printf("Plaintext: %s\n", plaintext)
}
