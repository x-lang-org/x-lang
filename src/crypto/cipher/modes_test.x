// Copyright 2024 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/crypto/cipher/modes_test.go
module cipher_test

import crypto.cipher as .
import reflect
import testing

struct Block_local {
    export block: Block,
}

export function (self_recv: Block_local).decrypt(dst: [byte], src: [byte]) {
    self_recv.block.decrypt(dst, src)
}

export function (self_recv: Block_local).encrypt(dst: [byte], src: [byte]) {
    self_recv.block.encrypt(dst, src)
}

export function (Block_local).block_size() -> integer {
    return 16
}

struct SpecialCTR {
    export stream: Stream,
}

export function (self_recv: SpecialCTR).xor_key_stream(dst: [byte], src: [byte]) {
    self_recv.stream.xor_key_stream(dst, src)
}

export function (Block_local).new_ctr(iv: [byte]) -> Stream {
    return SpecialCTR {}
}

export function test_ctr_able(mutable t: &testing::T) {
    let b = Block_local {}
    let s = new_ctr(b, ([byte])::with_length(16))
    {
        let (_, ok) = try_as<SpecialCTR>(s)
        if not ok {
            t.errorf("NewCTR did not return specialCTR")
        }
    }
}

struct SpecialCBC {
    export block_mode: BlockMode,
}

export function (self_recv: SpecialCBC).block_size() -> integer {
    return self_recv.block_mode.block_size()
}

export function (self_recv: SpecialCBC).crypt_blocks(dst: [byte], src: [byte]) {
    self_recv.block_mode.crypt_blocks(dst, src)
}

export function (Block_local).new_cbc_encrypter(iv: [byte]) -> BlockMode {
    return SpecialCBC {}
}

export function (Block_local).new_cbc_decrypter(iv: [byte]) -> BlockMode {
    return SpecialCBC {}
}

export function test_cbc_able(mutable t: &testing::T) {
    let b = Block_local {}
    let mutable s = new_cbc_encrypter(b, ([byte])::with_length(16))
    {
        let (_, ok) = try_as<SpecialCBC>(s)
        if not ok {
            t.errorf("NewCBCEncrypter did not return specialCBC")
        }
    }
    s = new_cbc_decrypter(b, ([byte])::with_length(16))
    {
        let (_, ok) = try_as<SpecialCBC>(s)
        if not ok {
            t.errorf("NewCBCDecrypter did not return specialCBC")
        }
    }
}

struct SpecialGCM {
    export aead: AEAD,
}

export function (self_recv: SpecialGCM).nonce_size() -> integer {
    return self_recv.aead.nonce_size()
}

export function (self_recv: SpecialGCM).open(dst: [byte], nonce: [byte], ciphertext: [byte], additional_data: [byte]) -> ([byte], Error) {
    return self_recv.aead.open(dst, nonce, ciphertext, additional_data)
}

export function (self_recv: SpecialGCM).overhead() -> integer {
    return self_recv.aead.overhead()
}

export function (self_recv: SpecialGCM).seal(dst: [byte], nonce: [byte], plaintext: [byte], additional_data: [byte]) -> [byte] {
    return self_recv.aead.seal(dst, nonce, plaintext, additional_data)
}

export function (Block_local).new_gcm(nonce_size: integer, tag_size: integer) -> (AEAD, Error) {
    return (SpecialGCM {}, nil)
}

export function test_gcm(mutable t: &testing::T) {
    let b = Block_local {}
    let (s, err) = new_gcm(b)
    if err != nil {
        t.errorf("NewGCM failed: %v", err)
    }
    {
        let (_, ok) = try_as<SpecialGCM>(s)
        if not ok {
            t.errorf("NewGCM did not return specialGCM")
        }
    }
}

// test_no_extra_methods makes sure we don't accidentally expose methods on the
// underlying implementations of modes.
export function test_no_extra_methods(t: &testing::T) {
    test_all_implementations(t, test_no_extra_methods_inner)
}

function test_no_extra_methods_inner(mutable t: &testing::T, new_block: ([byte]) -> Block) {
    let b = new_block(([byte])::with_length(16))
    let ctr = new_ctr(b, ([byte])::with_length(16))
    let ctr_expected = ["XORKeyStream"]
    {
        let got = exported_methods(ctr)
        if not reflect::deep_equal(got, ctr_expected) {
            t.errorf("CTR: got %v, want %v", got, ctr_expected)
        }
    }
    let mutable cbc = new_cbc_encrypter(b, ([byte])::with_length(16))
    let cbc_expected = ["BlockSize", "CryptBlocks", "SetIV"]
    {
        let got = exported_methods(cbc)
        if not reflect::deep_equal(got, cbc_expected) {
            t.errorf("CBC: got %v, want %v", got, cbc_expected)
        }
    }
    cbc = new_cbc_decrypter(b, ([byte])::with_length(16))
    {
        let got = exported_methods(cbc)
        if not reflect::deep_equal(got, cbc_expected) {
            t.errorf("CBC: got %v, want %v", got, cbc_expected)
        }
    }
    let (gcm, _) = new_gcm(b)
    let gcm_expected = ["NonceSize", "Open", "Overhead", "Seal"]
    {
        let got = exported_methods(gcm)
        if not reflect::deep_equal(got, gcm_expected) {
            t.errorf("GCM: got %v, want %v", got, gcm_expected)
        }
    }
}

function exported_methods(x: any) -> [string] {
    let mutable methods: [string] = nil
    let v = reflect::value_of(x)
    {
        let mutable i = 0
        while i < v.num_method() {
            if v.type().method(i).is_exported() {
                methods = methods.appending(v.type().method(i).name)
            }
            i += 1
        }
    }
    return methods
}
