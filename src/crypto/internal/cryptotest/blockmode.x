// Copyright 2024 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/crypto/internal/cryptotest/blockmode.go
module cryptotest

import bytes
import crypto.cipher
import testing

// MakeBlockMode returns a cipher.BlockMode instance.
// It expects iv.length() == b.BlockSize().
export type MakeBlockMode = (cipher::Block, [byte]) -> cipher::BlockMode

// test_block_mode performs a set of tests on cipher.BlockMode implementations,
// checking the documented requirements of CryptBlocks.
export function test_block_mode(t: &testing::T, block: cipher::Block, make_encrypter: MakeBlockMode, make_decrypter: MakeBlockMode) {
    let rng = new_rand_reader(t)
    let iv = ([byte])::with_length(block.block_size())
    rng.read(iv)
    test_block_mode_pair(t, block, make_encrypter, make_decrypter, iv)
}

function test_block_mode_pair(mutable t: &testing::T, b: cipher::Block, enc: MakeBlockMode, dec: MakeBlockMode, iv: [byte]) {
    t.run("Encryption", function(t: &testing::T) {
        test_block_mode_inner(t, enc, b, iv)
    })
    t.run("Decryption", function(t: &testing::T) {
        test_block_mode_inner(t, dec, b, iv)
    })
    t.run("Roundtrip", function(mutable t: &testing::T) {
        let rng = new_rand_reader(t)
        let block_size = enc(b, iv).block_size()
        {
            let dec_block_size = dec(b, iv).block_size()
            if dec_block_size != block_size {
                t.common.errorf("decryption blocksize different than encryption's; got %d, want %d", dec_block_size, block_size)
            }
        }
        let before = ([byte])::with_length(block_size * 2)
        let dst = ([byte])::with_length(block_size * 2)
        let after = ([byte])::with_length(block_size * 2)
        rng.read(before)
        enc(b, iv).crypt_blocks(dst, before)
        dec(b, iv).crypt_blocks(after, dst)
        if not bytes::equal(after, before) {
            t.common.errorf("plaintext is different after an encrypt/decrypt cycle; got %x, want %x", after, before)
        }
    })
}

function test_block_mode_inner(mutable t: &testing::T, bm: MakeBlockMode, b: cipher::Block, iv: [byte]) {
    let block_size = bm(b, iv).block_size()
    t.run("WrongIVLen", function(t: &testing::T) {
        let iv = ([byte])::with_length(b.block_size() + 1)
        must_panic(t, "IV length must equal block size", function() {
            bm(b, iv)
        })
    })
    t.run("EmptyInput", function(mutable t: &testing::T) {
        let rng = new_rand_reader(t)
        let src = ([byte])::with_length(block_size)
        let dst = ([byte])::with_length(block_size)
        rng.read(dst)
        let before = bytes::clone(dst)
        bm(b, iv).crypt_blocks(dst, src[..<0])
        if not bytes::equal(dst, before) {
            t.common.errorf("CryptBlocks modified dst on empty input; got %x, want %x", dst, before)
        }
    })
    t.run("AlterInput", function(mutable t: &testing::T) {
        let rng = new_rand_reader(t)
        let src = ([byte])::with_length(block_size * 2)
        let dst = ([byte])::with_length(block_size * 2)
        let before = ([byte])::with_length(block_size * 2)
        for length in [0, block_size, block_size * 2] {
            rng.read(src)
            before.copy_from(src)
            bm(b, iv).crypt_blocks(dst[..<length], src[..<length])
            if not bytes::equal(src, before) {
                t.common.errorf("CryptBlocks modified src; got %x, want %x", src, before)
            }
        }
    })
    t.run("Aliasing", function(mutable t: &testing::T) {
        let rng = new_rand_reader(t)
        let buff = ([byte])::with_length(block_size * 2)
        let expected_output = ([byte])::with_length(block_size * 2)
        for length in [0, block_size, block_size * 2] {
            rng.read(buff)
            bm(b, iv).crypt_blocks(expected_output[..<length], buff[..<length])
            bm(b, iv).crypt_blocks(buff[..<length], buff[..<length])
            if not bytes::equal(buff[..<length], expected_output[..<length]) {
                t.common.errorf("block cipher produced different output when dst = src; got %x, want %x", buff[..<length], expected_output[..<length])
            }
        }
    })
    t.run("OutOfBoundsWrite", function(mutable t: &testing::T) {
        let rng = new_rand_reader(t)
        let mutable src = ([byte])::with_length(block_size)
        rng.read(src)
        let buff = ([byte])::with_length(block_size * 3)
        let end_of_prefix = block_size
        let start_of_suffix = block_size * 2
        rng.read(buff[..<end_of_prefix])
        rng.read(buff[start_of_suffix..])
        let mutable dst = buff[end_of_prefix..<start_of_suffix]
        let init_prefix = ([byte])::with_length(block_size)
        let init_suffix = ([byte])::with_length(block_size)
        init_prefix.copy_from(buff[..<end_of_prefix])
        init_suffix.copy_from(buff[start_of_suffix..])
        bm(b, iv).crypt_blocks(dst, src)
        if not bytes::equal(buff[start_of_suffix..], init_suffix) {
            t.common.errorf("block cipher did out of bounds write after end of dst slice; got %x, want %x", buff[start_of_suffix..], init_suffix)
        }
        if not bytes::equal(buff[..<end_of_prefix], init_prefix) {
            t.common.errorf("block cipher did out of bounds write before beginning of dst slice; got %x, want %x", buff[..<end_of_prefix], init_prefix)
        }
        dst = buff[end_of_prefix..]
        bm(b, iv).crypt_blocks(dst, src)
        if not bytes::equal(buff[start_of_suffix..], init_suffix) {
            t.common.errorf("CryptBlocks modified dst past len(src); got %x, want %x", buff[start_of_suffix..], init_suffix)
        }
        src = ([byte])::with_length(block_size * 3)
        rng.read(src)
        must_panic(t, "output smaller than input", function() {
            bm(b, iv).crypt_blocks(dst, src)
        })
        if not bytes::equal(buff[start_of_suffix..], init_suffix) {
            t.common.errorf("block cipher did out of bounds write after end of dst slice; got %x, want %x", buff[start_of_suffix..], init_suffix)
        }
        if not bytes::equal(buff[..<end_of_prefix], init_prefix) {
            t.common.errorf("block cipher did out of bounds write before beginning of dst slice; got %x, want %x", buff[..<end_of_prefix], init_prefix)
        }
    })
    t.run("OutOfBoundsRead", function(mutable t: &testing::T) {
        let rng = new_rand_reader(t)
        let src = ([byte])::with_length(block_size)
        rng.read(src)
        let expected_dst = ([byte])::with_length(block_size)
        bm(b, iv).crypt_blocks(expected_dst, src)
        let buff = ([byte])::with_length(block_size * 3)
        let end_of_prefix = block_size
        let start_of_suffix = block_size * 2
        buff[end_of_prefix..<start_of_suffix].copy_from(src)
        rng.read(buff[..<end_of_prefix])
        rng.read(buff[start_of_suffix..])
        let test_dst = ([byte])::with_length(block_size)
        bm(b, iv).crypt_blocks(test_dst, buff[end_of_prefix..<start_of_suffix])
        if not bytes::equal(test_dst, expected_dst) {
            t.common.errorf("CryptBlocks affected by data outside of src slice bounds; got %x, want %x", test_dst, expected_dst)
        }
    })
    t.run("BufferOverlap", function(t: &testing::T) {
        let rng = new_rand_reader(t)
        let buff = ([byte])::with_length(block_size * 2)
        rng.read(buff)
        let mutable src = buff[..<block_size]
        let mutable dst = buff[1..<block_size + 1]
        must_panic(t, "invalid buffer overlap", function() {
            bm(b, iv).crypt_blocks(dst, src)
        })
        src = buff[..<block_size]
        dst = buff[block_size - 1..<2 * block_size - 1]
        must_panic(t, "invalid buffer overlap", function() {
            bm(b, iv).crypt_blocks(dst, src)
        })
        src = buff[block_size - 1..<2 * block_size - 1]
        dst = buff[..<block_size]
        must_panic(t, "invalid buffer overlap", function() {
            bm(b, iv).crypt_blocks(dst, src)
        })
    })
    t.run("PartialBlocks", function(t: &testing::T) {
        for src_size in [block_size - 1, block_size + 1, 2 * block_size - 1, 2 * block_size + 1] {
            let src = ([byte])::with_length(src_size)
            let dst = ([byte])::with_length(3 * block_size)
            must_panic(t, "input not full blocks", function() {
                bm(b, iv).crypt_blocks(dst, src)
            })
        }
    })
    t.run("KeepState", function(mutable t: &testing::T) {
        let rng = new_rand_reader(t)
        let src = ([byte])::with_length(block_size * 4)
        let serial_dst = ([byte])::with_length(block_size * 4)
        let composite_dst = ([byte])::with_length(block_size * 4)
        rng.read(src)
        let length = 2 * block_size
        let block = bm(b, iv)
        block.crypt_blocks(serial_dst, src[..<length])
        block.crypt_blocks(serial_dst[length..], src[length..])
        bm(b, iv).crypt_blocks(composite_dst, src)
        if not bytes::equal(serial_dst, composite_dst) {
            t.common.errorf("two successive CryptBlocks calls returned a different result than a single one; got %x, want %x", serial_dst, composite_dst)
        }
    })
}
