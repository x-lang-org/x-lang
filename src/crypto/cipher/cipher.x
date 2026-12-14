// Copyright 2010 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// Package cipher implements standard block cipher modes that can be wrapped
// around low-level block cipher implementations.
// See https://csrc.nist.gov/groups/ST/toolkit/BCM/current_modes.html
// and NIST Special Publication 800-38A.

// Translated from go1.27.5 src/crypto/cipher/cipher.go
module cipher

// A Block represents an implementation of block cipher
// using a given key. It provides the capability to encrypt
// or decrypt individual blocks. The mode implementations
// extend that capability to streams of blocks.
export interface Block {
    function block_size() -> integer
    function encrypt(dst: [byte], src: [byte])
    function decrypt(dst: [byte], src: [byte])
}

// A Stream represents a stream cipher.
export interface Stream {
    function xor_key_stream(dst: [byte], src: [byte])
}

// A BlockMode represents a block cipher running in a block-based mode (CBC,
// ECB etc).
export interface BlockMode {
    function block_size() -> integer
    function crypt_blocks(dst: [byte], src: [byte])
}

// AEAD is a cipher mode providing authenticated encryption with associated
// data. For a description of the methodology, see
// https://en.wikipedia.org/wiki/Authenticated_encryption.
export interface AEAD {
    function nonce_size() -> integer
    function overhead() -> integer
    function seal(dst: [byte], nonce: [byte], plaintext: [byte], additional_data: [byte]) -> [byte]
    function open(dst: [byte], nonce: [byte], ciphertext: [byte], additional_data: [byte]) -> ([byte], Error)
}
