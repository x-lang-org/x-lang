// Copyright 2024 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/crypto/internal/cryptotest/stream.go
module cryptotest

import bytes
import crypto.cipher
import crypto.subtle
import fmt
import strings
import testing

let buf_lens = [0, 1, 3, 4, 8, 10, 15, 16, 20, 32, 50, 4096, 5000]

let buf_cap = 10000

// MakeStream returns a cipher.Stream instance.
// Multiple calls to MakeStream must return equivalent instances,
// so for example the key and/or IV must be fixed.
export type MakeStream = () -> cipher::Stream

// test_stream performs a set of tests on cipher.Stream implementations,
// checking the documented requirements of XORKeyStream.
export function test_stream(mutable t: &testing::T, ms: MakeStream) {
    t.run("XORSemantics", function(mutable t: &testing::T) {
        if strings::contains(t.common.name(), "TestCFBStream") {
            t.common.skip("CFB implements cipher.Stream but does not follow XOR semantics")
        }
        t.run("Roundtrip", function(mutable t: &testing::T) {
            for length in buf_lens {
                t.run(fmt::sprintf("BuffLength=%d", length), function(mutable t: &testing::T) {
                    let rng = new_rand_reader(t)
                    let plaintext = ([byte])::with_length(length)
                    rng.read(plaintext)
                    let ciphertext = ([byte])::with_length(length)
                    let decrypted = ([byte])::with_length(length)
                    ms().xor_key_stream(ciphertext, plaintext)
                    ms().xor_key_stream(decrypted, ciphertext)
                    if not bytes::equal(decrypted, plaintext) {
                        t.common.errorf("plaintext is different after an encrypt/decrypt cycle; got %s, want %s", truncate_hex(decrypted), truncate_hex(plaintext))
                    }
                })
            }
        })
        t.run("DirectXOR", function(mutable t: &testing::T) {
            for length in buf_lens {
                t.run(fmt::sprintf("BuffLength=%d", length), function(mutable t: &testing::T) {
                    let rng = new_rand_reader(t)
                    let plaintext = ([byte])::with_length(length)
                    rng.read(plaintext)
                    let stream = ([byte])::with_length(length)
                    let direct_xor = ([byte])::with_length(length)
                    ms().xor_key_stream(stream, stream)
                    subtle::xor_bytes(direct_xor, stream, plaintext)
                    let ciphertext = ([byte])::with_length(length)
                    ms().xor_key_stream(ciphertext, plaintext)
                    if not bytes::equal(ciphertext, direct_xor) {
                        t.common.errorf("xor semantics were not preserved; got %s, want %s", truncate_hex(ciphertext), truncate_hex(direct_xor))
                    }
                })
            }
        })
    })
    t.run("EmptyInput", function(mutable t: &testing::T) {
        let rng = new_rand_reader(t)
        let src = ([byte])::with_length(100)
        let dst = ([byte])::with_length(100)
        rng.read(dst)
        let before = bytes::clone(dst)
        ms().xor_key_stream(dst, src[..<0])
        if not bytes::equal(dst, before) {
            t.common.errorf("XORKeyStream modified dst on empty input; got %s, want %s", truncate_hex(dst), truncate_hex(before))
        }
    })
    t.run("AlterInput", function(mutable t: &testing::T) {
        let rng = new_rand_reader(t)
        let src = ([byte])::with_length(buf_cap)
        let dst = ([byte])::with_length(buf_cap)
        let before = ([byte])::with_length(buf_cap)
        rng.read(src)
        for length in buf_lens {
            t.run(fmt::sprintf("BuffLength=%d", length), function(mutable t: &testing::T) {
                before.copy_from(src)
                ms().xor_key_stream(dst[..<length], src[..<length])
                if not bytes::equal(src, before) {
                    t.common.errorf("XORKeyStream modified src; got %s, want %s", truncate_hex(src), truncate_hex(before))
                }
            })
        }
    })
    t.run("Aliasing", function(mutable t: &testing::T) {
        let rng = new_rand_reader(t)
        let buff = ([byte])::with_length(buf_cap)
        let expected_output = ([byte])::with_length(buf_cap)
        for length in buf_lens {
            rng.read(buff)
            ms().xor_key_stream(expected_output[..<length], buff[..<length])
            ms().xor_key_stream(buff[..<length], buff[..<length])
            if not bytes::equal(buff[..<length], expected_output[..<length]) {
                t.common.errorf("block cipher produced different output when dst = src; got %x, want %x", buff[..<length], expected_output[..<length])
            }
        }
    })
    t.run("OutOfBoundsWrite", function(mutable t: &testing::T) {
        let rng = new_rand_reader(t)
        let plaintext = ([byte])::with_length(buf_cap)
        rng.read(plaintext)
        let ciphertext = ([byte])::with_length(buf_cap)
        for length in buf_lens {
            ciphertext.copy_from(plaintext)
            t.run(fmt::sprintf("BuffLength=%d", length), function(mutable t: &testing::T) {
                must_panic(t, "output smaller than input", function() {
                    ms().xor_key_stream(ciphertext[..<length], plaintext)
                })
                if not bytes::equal(ciphertext[length..], plaintext[length..]) {
                    t.common.errorf("XORKeyStream did out of bounds write; got %s, want %s", truncate_hex(ciphertext[length..]), truncate_hex(plaintext[length..]))
                }
            })
        }
    })
    t.run("BufferOverlap", function(mutable t: &testing::T) {
        let rng = new_rand_reader(t)
        let buff = ([byte])::with_length(buf_cap)
        rng.read(buff)
        for length in buf_lens {
            if length == 0 or length == 1 {
                continue
            }
            t.run(fmt::sprintf("BuffLength=%d", length), function(t: &testing::T) {
                let mutable src = buff[..<length]
                let mutable dst = buff[1..<length + 1]
                must_panic(t, "invalid buffer overlap", function() {
                    ms().xor_key_stream(dst, src)
                })
                src = buff[..<length]
                dst = buff[length - 1..<2 * length - 1]
                must_panic(t, "invalid buffer overlap", function() {
                    ms().xor_key_stream(dst, src)
                })
                src = buff[length - 1..<2 * length - 1]
                dst = buff[..<length]
                must_panic(t, "invalid buffer overlap", function() {
                    ms().xor_key_stream(dst, src)
                })
            })
        }
    })
    t.run("KeepState", function(mutable t: &testing::T) {
        let rng = new_rand_reader(t)
        let plaintext = ([byte])::with_length(buf_cap)
        rng.read(plaintext)
        let ciphertext = ([byte])::with_length(buf_cap)
        ms().xor_key_stream(ciphertext, plaintext)
        for step in buf_lens {
            if step == 0 {
                continue
            }
            let step_msg = fmt::sprintf("step %d: ", step)
            let dst = ([byte])::with_length(buf_cap)
            let stream = ms()
            let mutable i = 0
            while i + step < plaintext.length() {
                stream.xor_key_stream(dst[i..], plaintext[i..<i + step])
                i += step
            }
            stream.xor_key_stream(dst[i..], plaintext[i..])
            if not bytes::equal(dst, ciphertext) {
                t.common.errorf(step_msg + "successive XORKeyStream calls returned a different result than a single one; got %s, want %s", truncate_hex(dst), truncate_hex(ciphertext))
            }
        }
    })
}

// test_stream_from_block creates a Stream from a cipher.Block used in a
// cipher.BlockMode. It addresses Issue 68377 by checking for a panic when the
// BlockMode uses an IV with incorrect length.
// For a valid IV, it also runs all TestStream tests on the resulting stream.
export function test_stream_from_block(mutable t: &testing::T, block: cipher::Block, block_mode: (cipher::Block, [byte]) -> cipher::Stream) {
    t.run("WrongIVLen", function(mutable t: &testing::T) {
        t.common.skip("see Issue 68377")
        let rng = new_rand_reader(t)
        let iv = ([byte])::with_length(block.block_size() + 1)
        rng.read(iv)
        must_panic(t, "IV length must equal block size", function() {
            block_mode(block, iv)
        })
    })
    t.run("BlockModeStream", function(t: &testing::T) {
        let rng = new_rand_reader(t)
        let iv = ([byte])::with_length(block.block_size())
        rng.read(iv)
        test_stream(t, function() -> cipher::Stream {
            return block_mode(block, iv)
        })
    })
}

function truncate_hex(b: [byte]) -> string {
    let num_vals = 50
    if b.length() <= num_vals {
        return fmt::sprintf("%x", b)
    }
    return fmt::sprintf("%x...", b[..<num_vals])
}
