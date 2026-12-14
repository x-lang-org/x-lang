// Copyright 2024 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/crypto/internal/cryptotest/block.go
module cryptotest

import bytes
import crypto.cipher
import testing

export type MakeBlock = ([byte]) -> (cipher::Block, Error)

// test_block performs a set of tests on cipher.Block implementations, checking
// the documented requirements of BlockSize, Encrypt, and Decrypt.
export function test_block(mutable t: &testing::T, key_size: integer, mb: MakeBlock) {
    let key = ([byte])::with_length(key_size)
    new_rand_reader(t).read(key)
    t.common.logf("Cipher key: 0x%x", key)
    let (block, err) = mb(key)
    if err != nil {
        t.common.fatal(err)
    }
    let block_size = block.block_size()
    t.run("Encryption", function(t: &testing::T) {
        test_cipher(t, block.encrypt, block_size)
    })
    t.run("Decryption", function(t: &testing::T) {
        test_cipher(t, block.decrypt, block_size)
    })
    t.run("Roundtrip", function(mutable t: &testing::T) {
        let rng = new_rand_reader(t)
        let mutable before = ([byte])::with_length(block_size)
        let ciphertext = ([byte])::with_length(block_size)
        let mutable after = ([byte])::with_length(block_size)
        rng.read(before)
        block.encrypt(ciphertext, before)
        block.decrypt(after, ciphertext)
        if not bytes::equal(after, before) {
            t.common.errorf("plaintext is different after an encrypt/decrypt cycle; got %x, want %x", after, before)
        }
        let mutable plaintext: [byte] = nil
        (before, plaintext, after) = (([byte])::with_length(block_size), ([byte])::with_length(block_size), ([byte])::with_length(block_size))
        rng.read(before)
        block.decrypt(plaintext, before)
        block.encrypt(after, plaintext)
        if not bytes::equal(after, before) {
            t.common.errorf("ciphertext is different after a decrypt/encrypt cycle; got %x, want %x", after, before)
        }
    })
}

function test_cipher(mutable t: &testing::T, cipher: ([byte], [byte]) -> unit, block_size: integer) {
    t.run("AlterInput", function(mutable t: &testing::T) {
        let rng = new_rand_reader(t)
        let src = ([byte])::with_length(block_size * 2)
        let before = ([byte])::with_length(block_size * 2)
        rng.read(src)
        before.copy_from(src)
        let dst = ([byte])::with_length(block_size)
        cipher(dst, src)
        if not bytes::equal(src, before) {
            t.common.errorf("block cipher modified src; got %x, want %x", src, before)
        }
    })
    t.run("Aliasing", function(mutable t: &testing::T) {
        let rng = new_rand_reader(t)
        let buff = ([byte])::with_length(block_size)
        let expected_output = ([byte])::with_length(block_size)
        rng.read(buff)
        cipher(expected_output, buff)
        cipher(buff, buff)
        if not bytes::equal(buff, expected_output) {
            t.common.errorf("block cipher produced different output when dst = src; got %x, want %x", buff, expected_output)
        }
    })
    t.run("OutOfBoundsWrite", function(mutable t: &testing::T) {
        let rng = new_rand_reader(t)
        let src = ([byte])::with_length(block_size)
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
        cipher(dst, src)
        if not bytes::equal(buff[start_of_suffix..], init_suffix) {
            t.common.errorf("block cipher did out of bounds write after end of dst slice; got %x, want %x", buff[start_of_suffix..], init_suffix)
        }
        if not bytes::equal(buff[..<end_of_prefix], init_prefix) {
            t.common.errorf("block cipher did out of bounds write before beginning of dst slice; got %x, want %x", buff[..<end_of_prefix], init_prefix)
        }
        dst = buff[end_of_prefix..]
        cipher(dst, src)
        if not bytes::equal(buff[start_of_suffix..], init_suffix) {
            t.common.errorf("block cipher modified dst past BlockSize bytes; got %x, want %x", buff[start_of_suffix..], init_suffix)
        }
    })
    t.run("OutOfBoundsRead", function(mutable t: &testing::T) {
        let rng = new_rand_reader(t)
        let src = ([byte])::with_length(block_size)
        rng.read(src)
        let expected_dst = ([byte])::with_length(block_size)
        cipher(expected_dst, src)
        let buff = ([byte])::with_length(block_size * 3)
        let end_of_prefix = block_size
        let start_of_suffix = block_size * 2
        buff[end_of_prefix..<start_of_suffix].copy_from(src)
        rng.read(buff[..<end_of_prefix])
        rng.read(buff[start_of_suffix..])
        let test_dst = ([byte])::with_length(block_size)
        cipher(test_dst, buff[end_of_prefix..<start_of_suffix])
        if not bytes::equal(test_dst, expected_dst) {
            t.common.errorf("block cipher affected by data outside of src slice bounds; got %x, want %x", test_dst, expected_dst)
        }
        cipher(test_dst, buff[end_of_prefix..])
        if not bytes::equal(test_dst, expected_dst) {
            t.common.errorf("block cipher affected by src data beyond BlockSize bytes; got %x, want %x", buff[start_of_suffix..], expected_dst)
        }
    })
    t.run("NonZeroDst", function(mutable t: &testing::T) {
        let rng = new_rand_reader(t)
        let src = ([byte])::with_length(block_size)
        rng.read(src)
        let mutable expected_dst = ([byte])::with_length(block_size)
        cipher(expected_dst, src)
        let dst = ([byte])::with_length(block_size * 2)
        rng.read(dst)
        expected_dst = expected_dst.extend(dst[block_size..])
        cipher(dst, src)
        if not bytes::equal(dst, expected_dst) {
            t.common.errorf("block cipher behavior differs when given non-zero dst; got %x, want %x", dst, expected_dst)
        }
    })
    t.run("BufferOverlap", function(t: &testing::T) {
        let rng = new_rand_reader(t)
        let buff = ([byte])::with_length(block_size * 2)
        rng.read(buff)
        let mutable src = buff[..<block_size]
        let mutable dst = buff[1..<block_size + 1]
        must_panic(t, "invalid buffer overlap", function() {
            cipher(dst, src)
        })
        src = buff[..<block_size]
        dst = buff[block_size - 1..<2 * block_size - 1]
        must_panic(t, "invalid buffer overlap", function() {
            cipher(dst, src)
        })
        src = buff[block_size - 1..<2 * block_size - 1]
        dst = buff[..<block_size]
        must_panic(t, "invalid buffer overlap", function() {
            cipher(dst, src)
        })
    })
    t.run("ShortBlock", function(t: &testing::T) {
        let byte_slice = function(n: integer) -> [byte] {
            return ([byte])::with_length(n + 1)[0..<n]
        }
        must_panic(t, "input not full block", function() {
            cipher(byte_slice(block_size), byte_slice(block_size - 1))
        })
        must_panic(t, "output not full block", function() {
            cipher(byte_slice(block_size - 1), byte_slice(block_size))
        })
        must_panic(t, "input not full block", function() {
            cipher(byte_slice(1), byte_slice(1))
        })
        must_panic(t, "input not full block", function() {
            cipher(byte_slice(100), byte_slice(1))
        })
        must_panic(t, "output not full block", function() {
            cipher(byte_slice(1), byte_slice(100))
        })
    })
}

function must_panic(mutable t: &testing::T, msg: string, f: () -> unit) {
    t.common.helper()
    defer function() {
        t.common.helper()
        let err = recover()
        if err == nil {
            t.common.errorf("function did not panic for %q", msg)
        }
    }()
    f()
}
