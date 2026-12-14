// Copyright 2012 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/crypto/cipher/example_test.go
module cipher_test

import bytes
import crypto.aes
import crypto.cipher
import crypto.rand
import encoding.hex
import fmt
import io
import os

export function example_new_gcm_encrypt() {
    let (key, _) = hex::decode_string("6368616e676520746869732070617373776f726420746f206120736563726574")
    let plaintext = "exampleplaintext" as [byte]
    let (block, mutable err) = aes::new_cipher(key)
    if err != nil {
        panic(err.error())
    }
    let mutable aesgcm: cipher::AEAD = nil
    (aesgcm, err) = cipher::new_gcm(block)
    if err != nil {
        panic(err.error())
    }
    let nonce = ([byte])::with_length(aesgcm.nonce_size())
    {
        let (_, err) = io::read_full(rand::reader, nonce)
        if err != nil {
            panic(err.error())
        }
    }
    let ciphertext = aesgcm.seal(nil, nonce, plaintext, nil)
    fmt::printf("%x\n", ciphertext)
}

export function example_new_gcm_decrypt() {
    let (key, _) = hex::decode_string("6368616e676520746869732070617373776f726420746f206120736563726574")
    let (ciphertext, _) = hex::decode_string("c3aaa29f002ca75870806e44086700f62ce4d43e902b3888e23ceff797a7a471")
    let (nonce, _) = hex::decode_string("64a9433eae7ccceee2fc0eda")
    let (block, mutable err) = aes::new_cipher(key)
    if err != nil {
        panic(err.error())
    }
    let mutable aesgcm: cipher::AEAD = nil
    (aesgcm, err) = cipher::new_gcm(block)
    if err != nil {
        panic(err.error())
    }
    let mutable plaintext: [byte] = nil
    (plaintext, err) = aesgcm.open(nil, nonce, ciphertext, nil)
    if err != nil {
        panic(err.error())
    }
    fmt::printf("%s\n", plaintext)
}

export function example_new_cbc_decrypter() {
    let (key, _) = hex::decode_string("6368616e676520746869732070617373")
    let (mutable ciphertext, _) = hex::decode_string("73c86d43a9d700a253a96c85b0f6b03ac9792e0e757f869cca306bd3cba1c62b")
    let (block, err) = aes::new_cipher(key)
    if err != nil {
        panic(err)
    }
    if ciphertext.length() < aes::BLOCK_SIZE {
        panic("ciphertext too short")
    }
    let iv = ciphertext[..<aes::BLOCK_SIZE]
    ciphertext = ciphertext[aes::BLOCK_SIZE..]
    if ciphertext.length() % aes::BLOCK_SIZE != 0 {
        panic("ciphertext is not a multiple of the block size")
    }
    let mode = cipher::new_cbc_decrypter(block, iv)
    mode.crypt_blocks(ciphertext, ciphertext)
    fmt::printf("%s\n", ciphertext)
}

export function example_new_cbc_encrypter() {
    let (key, _) = hex::decode_string("6368616e676520746869732070617373")
    let plaintext = "exampleplaintext" as [byte]
    if plaintext.length() % aes::BLOCK_SIZE != 0 {
        panic("plaintext is not a multiple of the block size")
    }
    let (block, err) = aes::new_cipher(key)
    if err != nil {
        panic(err)
    }
    let ciphertext = ([byte])::with_length(aes::BLOCK_SIZE + plaintext.length())
    let iv = ciphertext[..<aes::BLOCK_SIZE]
    {
        let (_, err) = io::read_full(rand::reader, iv)
        if err != nil {
            panic(err)
        }
    }
    let mode = cipher::new_cbc_encrypter(block, iv)
    mode.crypt_blocks(ciphertext[aes::BLOCK_SIZE..], plaintext)
    fmt::printf("%x\n", ciphertext)
}

export function example_new_cfb_decrypter() {
    let (key, _) = hex::decode_string("6368616e676520746869732070617373")
    let (mutable ciphertext, _) = hex::decode_string("7dd015f06bec7f1b8f6559dad89f4131da62261786845100056b353194ad")
    let (block, err) = aes::new_cipher(key)
    if err != nil {
        panic(err)
    }
    if ciphertext.length() < aes::BLOCK_SIZE {
        panic("ciphertext too short")
    }
    let iv = ciphertext[..<aes::BLOCK_SIZE]
    ciphertext = ciphertext[aes::BLOCK_SIZE..]
    let stream = cipher::new_cfb_decrypter(block, iv)
    stream.xor_key_stream(ciphertext, ciphertext)
    fmt::printf("%s", ciphertext)
}

export function example_new_cfb_encrypter() {
    let (key, _) = hex::decode_string("6368616e676520746869732070617373")
    let plaintext = "some plaintext" as [byte]
    let (block, err) = aes::new_cipher(key)
    if err != nil {
        panic(err)
    }
    let ciphertext = ([byte])::with_length(aes::BLOCK_SIZE + plaintext.length())
    let iv = ciphertext[..<aes::BLOCK_SIZE]
    {
        let (_, err) = io::read_full(rand::reader, iv)
        if err != nil {
            panic(err)
        }
    }
    let stream = cipher::new_cfb_encrypter(block, iv)
    stream.xor_key_stream(ciphertext[aes::BLOCK_SIZE..], plaintext)
    fmt::printf("%x\n", ciphertext)
}

export function example_new_ctr() {
    let (key, _) = hex::decode_string("6368616e676520746869732070617373")
    let plaintext = "some plaintext" as [byte]
    let (block, err) = aes::new_cipher(key)
    if err != nil {
        panic(err)
    }
    let ciphertext = ([byte])::with_length(aes::BLOCK_SIZE + plaintext.length())
    let iv = ciphertext[..<aes::BLOCK_SIZE]
    {
        let (_, err) = io::read_full(rand::reader, iv)
        if err != nil {
            panic(err)
        }
    }
    let mutable stream = cipher::new_ctr(block, iv)
    stream.xor_key_stream(ciphertext[aes::BLOCK_SIZE..], plaintext)
    let plaintext2 = ([byte])::with_length(plaintext.length())
    stream = cipher::new_ctr(block, iv)
    stream.xor_key_stream(plaintext2, ciphertext[aes::BLOCK_SIZE..])
    fmt::printf("%s\n", plaintext2)
}

export function example_new_ofb() {
    let (key, _) = hex::decode_string("6368616e676520746869732070617373")
    let plaintext = "some plaintext" as [byte]
    let (block, err) = aes::new_cipher(key)
    if err != nil {
        panic(err)
    }
    let ciphertext = ([byte])::with_length(aes::BLOCK_SIZE + plaintext.length())
    let iv = ciphertext[..<aes::BLOCK_SIZE]
    {
        let (_, err) = io::read_full(rand::reader, iv)
        if err != nil {
            panic(err)
        }
    }
    let mutable stream = cipher::new_ofb(block, iv)
    stream.xor_key_stream(ciphertext[aes::BLOCK_SIZE..], plaintext)
    let plaintext2 = ([byte])::with_length(plaintext.length())
    stream = cipher::new_ofb(block, iv)
    stream.xor_key_stream(plaintext2, ciphertext[aes::BLOCK_SIZE..])
    fmt::printf("%s\n", plaintext2)
}

export function example_stream_reader() {
    let (key, _) = hex::decode_string("6368616e676520746869732070617373")
    let (encrypted, _) = hex::decode_string("cf0495cc6f75dafc23948538e79904a9")
    let b_reader = bytes::new_reader(encrypted)
    let (block, err) = aes::new_cipher(key)
    if err != nil {
        panic(err)
    }
    let iv: [byte; aes::BLOCK_SIZE] = ([byte; 16])::zero()
    let stream = cipher::new_ofb(block, iv[..])
    let reader = &cipher::StreamReader { s: stream, r: b_reader }
    {
        let (_, err) = io::copy(os::stdout, reader)
        if err != nil {
            panic(err)
        }
    }
}

export function example_stream_writer() {
    let (key, _) = hex::decode_string("6368616e676520746869732070617373")
    let b_reader = bytes::new_reader("some secret text" as [byte])
    let (block, err) = aes::new_cipher(key)
    if err != nil {
        panic(err)
    }
    let iv: [byte; aes::BLOCK_SIZE] = ([byte; 16])::zero()
    let stream = cipher::new_ofb(block, iv[..])
    let mutable out = bytes::Buffer {}
    let writer = &cipher::StreamWriter { s: stream, w: &out }
    {
        let (_, err) = io::copy(writer, b_reader)
        if err != nil {
            panic(err)
        }
    }
    fmt::printf("%x\n", out.bytes())
}
