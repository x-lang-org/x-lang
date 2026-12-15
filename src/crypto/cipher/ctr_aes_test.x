// Copyright 2009 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// CTR AES test vectors.
// See U.S. National Institute of Standards and Technology (NIST)
// Special Publication 800-38A, ``Recommendation for Block Cipher
// Modes of Operation,'' 2001 Edition, pp. 55-58.

// X 0.0.1 — src/crypto/cipher/ctr_aes_test.x
module cipher_test

import bytes
import crypto.aes
import crypto.cipher
import crypto.internal.boring
import crypto.internal.cryptotest
import crypto.internal.fips140.aes as fipsaes
import encoding.binary
import encoding.hex
import fmt
import math.rand
import sort
import strings
import testing

let common_counter: [byte] = [0xf0, 0xf1, 0xf2, 0xf3, 0xf4, 0xf5, 0xf6, 0xf7, 0xf8, 0xf9, 0xfa, 0xfb, 0xfc, 0xfd, 0xfe, 0xff]

let ctr_aes_tests: [struct { name: string, key: [byte], iv: [byte], in: [byte], out: [byte] }] = [struct { name: string, key: [byte], iv: [byte], in: [byte], out: [byte] } {
    name: "CTR-AES128",
    key: common_key128,
    iv: common_counter,
    in: common_input,
    out: [
        0x87, 0x4d, 0x61, 0x91, 0xb6, 0x20, 0xe3, 0x26, 0x1b, 0xef, 0x68, 0x64, 0x99, 0x0d, 0xb6,
        0xce, 0x98, 0x06, 0xf6, 0x6b, 0x79, 0x70, 0xfd, 0xff, 0x86, 0x17, 0x18, 0x7b, 0xb9, 0xff,
        0xfd, 0xff, 0x5a, 0xe4, 0xdf, 0x3e, 0xdb, 0xd5, 0xd3, 0x5e, 0x5b, 0x4f, 0x09, 0x02, 0x0d,
        0xb0, 0x3e, 0xab, 0x1e, 0x03, 0x1d, 0xda, 0x2f, 0xbe, 0x03, 0xd1, 0x79, 0x21, 0x70, 0xa0,
        0xf3, 0x00, 0x9c, 0xee
    ],
}, struct { name: string, key: [byte], iv: [byte], in: [byte], out: [byte] } {
    name: "CTR-AES192",
    key: common_key192,
    iv: common_counter,
    in: common_input,
    out: [
        0x1a, 0xbc, 0x93, 0x24, 0x17, 0x52, 0x1c, 0xa2, 0x4f, 0x2b, 0x04, 0x59, 0xfe, 0x7e, 0x6e,
        0x0b, 0x09, 0x03, 0x39, 0xec, 0x0a, 0xa6, 0xfa, 0xef, 0xd5, 0xcc, 0xc2, 0xc6, 0xf4, 0xce,
        0x8e, 0x94, 0x1e, 0x36, 0xb2, 0x6b, 0xd1, 0xeb, 0xc6, 0x70, 0xd1, 0xbd, 0x1d, 0x66, 0x56,
        0x20, 0xab, 0xf7, 0x4f, 0x78, 0xa7, 0xf6, 0xd2, 0x98, 0x09, 0x58, 0x5a, 0x97, 0xda, 0xec,
        0x58, 0xc6, 0xb0, 0x50
    ],
}, struct { name: string, key: [byte], iv: [byte], in: [byte], out: [byte] } {
    name: "CTR-AES256",
    key: common_key256,
    iv: common_counter,
    in: common_input,
    out: [
        0x60, 0x1e, 0xc3, 0x13, 0x77, 0x57, 0x89, 0xa5, 0xb7, 0xa7, 0xf5, 0x04, 0xbb, 0xf3, 0xd2,
        0x28, 0xf4, 0x43, 0xe3, 0xca, 0x4d, 0x62, 0xb5, 0x9a, 0xca, 0x84, 0xe9, 0x90, 0xca, 0xca,
        0xf5, 0xc5, 0x2b, 0x09, 0x30, 0xda, 0xa2, 0x3d, 0xe9, 0x4c, 0xe8, 0x70, 0x17, 0xba, 0x2d,
        0x84, 0x98, 0x8d, 0xdf, 0xc9, 0xc5, 0x8d, 0xb6, 0x7a, 0xad, 0xa6, 0x13, 0xc2, 0xdd, 0x08,
        0x45, 0x79, 0x41, 0xa6
    ],
}]

export function test_ctr_aes(t: &testing::T) {
    cryptotest::test_all_implementations(t, "aes", test_ctr_aes_inner)
}

function test_ctr_aes_inner(mutable t: &testing::T) {
    for tt in ctr_aes_tests {
        let test = tt.name
        let (c, err) = aes::new_cipher(tt.key)
        if err != nil {
            t.errorf("%s: NewCipher(%d bytes) = %s", test, tt.key.length(), err)
            continue
        }
        {
            let mutable j = 0
            while j <= 5 {
                let in = tt.in[0..<tt.in.length() - j]
                let ctr = cipher::new_ctr(c, tt.iv)
                let encrypted = ([byte])::with_length(in.length())
                ctr.xor_key_stream(encrypted, in)
                {
                    let out = tt.out[..<in.length()]
                    if not bytes::equal(out, encrypted) {
                        t.errorf("%s/%d: CTR\ninpt %x\nhave %x\nwant %x", test, in.length(), in, encrypted, out)
                    }
                }
                j += 5
            }
        }
        {
            let mutable j = 0
            while j <= 7 {
                let in = tt.out[0..<tt.out.length() - j]
                let ctr = cipher::new_ctr(c, tt.iv)
                let plain = ([byte])::with_length(in.length())
                ctr.xor_key_stream(plain, in)
                {
                    let out = tt.in[..<in.length()]
                    if not bytes::equal(out, plain) {
                        t.errorf("%s/%d: CTRReader\nhave %x\nwant %x", test, out.length(), plain, out)
                    }
                }
                j += 7
            }
        }
        if t.failed() {
            break
        }
    }
}

function make_testing_ciphers(aes_block: cipher::Block, iv: [byte]) -> (cipher::Stream, cipher::Stream) {
    return (cipher::new_ctr(wrap(aes_block), iv), cipher::new_ctr(aes_block, iv))
}

// test_ctr_aes_blocks8_fast_path_matches_generic ensures the overflow aware branch
// produces identical keystreams to the generic counter walker across
// representative IVs, including near-overflow cases.
export function test_ctr_aes_blocks8_fast_path_matches_generic(mutable t: &testing::T) {
    let key = ([byte])::with_length(aes::BLOCK_SIZE)
    let (block, err) = aes::new_cipher(key)
    if err != nil {
        t.fatal(err)
    }
    {
        let (_, ok) = try_as<&fipsaes::Block>(block)
        if not ok {
            t.skip("requires crypto/internal/fips140/aes")
        }
    }
    let keystream = ([byte])::with_length(8 * aes::BLOCK_SIZE)
    let test_cases: [struct { name: string, hi: uint64, lo: uint64 }] = [struct { name: string, hi: uint64, lo: uint64 } { name: "Zero", hi: 0, lo: 0 }, struct { name: string, hi: uint64, lo: uint64 } { name: "NearOverflowMinus7", hi: 1, lo: ~(0 as uint64) - 7 }, struct { name: string, hi: uint64, lo: uint64 } { name: "NearOverflowMinus6", hi: 2, lo: ~(0 as uint64) - 6 }, struct { name: string, hi: uint64, lo: uint64 } { name: "Overflow", hi: 0, lo: ~(0 as uint64) }]
    for tc in test_cases {
        t.run(tc.name, function(mutable t: &testing::T) {
            let iv: [byte; aes::BLOCK_SIZE] = ([byte; 16])::zero()
            binary::big_endian.put_uint64(iv[0..<8], tc.hi)
            binary::big_endian.put_uint64(iv[8..], tc.lo)
            let (generic, multiblock) = make_testing_ciphers(block, iv[..])
            let generic_out = ([byte])::with_length(keystream.length())
            let multiblock_out = ([byte])::with_length(keystream.length())
            generic.xor_key_stream(generic_out, keystream)
            multiblock.xor_key_stream(multiblock_out, keystream)
            if not bytes::equal(multiblock_out, generic_out) {
                t.fatalf("mismatch for iv %#x:%#x\n" + "asm keystream: %x\n" + "gen keystream: %x\n" + "asm counters: %x\n" + "gen counters: %x", tc.hi, tc.lo, multiblock_out, generic_out, extract_counters(block, multiblock_out), extract_counters(block, generic_out))
            }
        })
    }
}

function rand_bytes(mutable t: &testing::T, mutable r: &rand::Rand, count: integer) -> [byte] {
    t.helper()
    let buf = ([byte])::with_length(count)
    let (n, err) = r.read(buf)
    if err != nil {
        t.fatal(err)
    }
    if n != count {
        t.fatal("short read from Rand")
    }
    return buf
}

const AES_BLOCK_SIZE = 16

interface CtrAble {
    function new_ctr(iv: [byte]) -> cipher::Stream
}

// Verify that multiblock AES CTR (src/crypto/aes/ctr_*.s)
// produces the same results as generic single-block implementation.
// This test runs checks on random IV.
export function test_ctr_aes_multiblock_random_iv(mutable t: &testing::T) {
    let r = rand::new(rand::new_source(54321))
    let iv = rand_bytes(t, r, AES_BLOCK_SIZE)
    const SIZE = 100
    for key_size in (([integer]) { 16, 24, 32 }) {
        t.run(fmt::sprintf("keySize=%d", key_size), function(mutable t: &testing::T) {
            let key = rand_bytes(t, r, key_size)
            let (aes_block, err) = aes::new_cipher(key)
            if err != nil {
                t.fatal(err)
            }
            let (generic_ctr, _) = make_testing_ciphers(aes_block, iv)
            let plaintext = rand_bytes(t, r, SIZE)
            let generic_ciphertext = ([byte])::with_length(plaintext.length())
            generic_ctr.xor_key_stream(generic_ciphertext, plaintext)
            {
                let mutable part1_iter_0 = 0
                while part1_iter_0 <= SIZE {
                    let mutable part1 = part1_iter_0
                    t.run(fmt::sprintf("part1=%d", part1), function(mutable t: &testing::T) {
                        {
                            let mutable part2_iter_1 = 0
                            while part2_iter_1 <= SIZE - part1 {
                                let mutable part2 = part2_iter_1
                                t.run(fmt::sprintf("part2=%d", part2), function(mutable t: &testing::T) {
                                    let (_, multiblock_ctr) = make_testing_ciphers(aes_block, iv)
                                    let multiblock_ciphertext = ([byte])::with_length(plaintext.length())
                                    multiblock_ctr.xor_key_stream(multiblock_ciphertext[..<part1], plaintext[..<part1])
                                    multiblock_ctr.xor_key_stream(multiblock_ciphertext[part1..<part1 + part2], plaintext[part1..<part1 + part2])
                                    multiblock_ctr.xor_key_stream(multiblock_ciphertext[part1 + part2..], plaintext[part1 + part2..])
                                    if not bytes::equal(generic_ciphertext, multiblock_ciphertext) {
                                        t.fatal("multiblock CTR's output does not match generic CTR's output")
                                    }
                                })
                                part2_iter_1 += 1
                            }
                        }
                    })
                    part1_iter_0 += 1
                }
            }
        })
    }
}

function parse_hex(str: string) -> [byte] {
    let (b, err) = hex::decode_string(strings::replace_all(str, " ", ""))
    if err != nil {
        panic(err)
    }
    return b
}

// Verify that multiblock AES CTR (src/crypto/aes/ctr_*.s)
// produces the same results as generic single-block implementation.
// This test runs checks on edge cases (IV overflows).
export function test_ctr_aes_multiblock_overflow_iv(mutable t: &testing::T) {
    let r = rand::new(rand::new_source(987654))
    const SIZE = 4096
    let plaintext = rand_bytes(t, r, SIZE)
    let ivs: [[byte]] = [
        parse_hex("00 00 00 00 00 00 00 00   FF FF FF FF FF FF FF FF"),
        parse_hex("FF FF FF FF FF FF FF FF   FF FF FF FF FF FF FF FF"),
        parse_hex("FF FF FF FF FF FF FF FF   00 00 00 00 00 00 00 00"),
        parse_hex("FF FF FF FF FF FF FF FF   FF FF FF FF FF FF FF fe"),
        parse_hex("00 00 00 00 00 00 00 00   FF FF FF FF FF FF FF fe"),
        parse_hex("FF FF FF FF FF FF FF FF   FF FF FF FF FF FF FF 00"),
        parse_hex("00 00 00 00 00 00 00 01   FF FF FF FF FF FF FF 00"),
        parse_hex("00 00 00 00 00 00 00 01   FF FF FF FF FF FF FF FF"),
        parse_hex("00 00 00 00 00 00 00 01   FF FF FF FF FF FF FF fe"),
        parse_hex("00 00 00 00 00 00 00 01   FF FF FF FF FF FF FF 00")
    ]
    for key_size in (([integer]) { 16, 24, 32 }) {
        t.run(fmt::sprintf("keySize=%d", key_size), function(mutable t: &testing::T) {
            for iv in ivs {
                let key = rand_bytes(t, r, key_size)
                let (aes_block, err) = aes::new_cipher(key)
                if err != nil {
                    t.fatal(err)
                }
                t.run(fmt::sprintf("iv=%s", hex::encode_to_string(iv)), function(mutable t: &testing::T) {
                    for offset in (([integer]) { 0, 1, 16, 1024 }) {
                        t.run(fmt::sprintf("offset=%d", offset), function(mutable t: &testing::T) {
                            let (generic_ctr, multiblock_ctr) = make_testing_ciphers(aes_block, iv)
                            let generic_ciphertext = ([byte])::with_length(SIZE)
                            generic_ctr.xor_key_stream(generic_ciphertext, plaintext)
                            let multiblock_ciphertext = ([byte])::with_length(SIZE)
                            multiblock_ctr.xor_key_stream(multiblock_ciphertext, plaintext[..<offset])
                            multiblock_ctr.xor_key_stream(multiblock_ciphertext[offset..], plaintext[offset..])
                            if not bytes::equal(generic_ciphertext, multiblock_ciphertext) {
                                t.fatal("multiblock CTR's output does not match generic CTR's output")
                            }
                        })
                    }
                })
            }
        })
    }
}

// Check that method XORKeyStreamAt works correctly.
export function test_ctr_aes_multiblock_xor_key_stream_at(mutable t: &testing::T) {
    if boring::ENABLED {
        t.skip("XORKeyStreamAt is not available in boring mode")
    }
    let mutable r = rand::new(rand::new_source(12345))
    const SIZE = 32 * 1024 * 1024
    let plaintext = rand_bytes(t, r, SIZE)
    for key_size in (([integer]) { 16, 24, 32 }) {
        t.run(fmt::sprintf("keySize=%d", key_size), function(mutable t: &testing::T) {
            let key = rand_bytes(t, r, key_size)
            let iv = rand_bytes(t, r, AES_BLOCK_SIZE)
            let (aes_block, err) = aes::new_cipher(key)
            if err != nil {
                t.fatal(err)
            }
            let (generic_ctr, _) = make_testing_ciphers(aes_block, iv)
            let mutable ctr_at = fipsaes::new_ctr(assert_as<&fipsaes::Block>(aes_block), iv)
            let generic_ciphertext = ([byte])::with_length(SIZE)
            generic_ctr.xor_key_stream(generic_ciphertext, plaintext)
            let multiblock_ciphertext = ([byte])::with_length(SIZE)
            // Split the range to random slices.
            const N = 1000
            let mutable boundaries = ([integer])::with_capacity(N + 2)
            {
                let mutable i = 0
                while i < N {
                    boundaries = boundaries.appending(r.intn(SIZE))
                    i += 1
                }
            }
            boundaries = boundaries.appending(0)
            boundaries = boundaries.appending(SIZE)
            sort::ints(boundaries)
            for i in r.perm(N + 1) {
                let begin = boundaries[i]
                let end = boundaries[i + 1]
                ctr_at.xor_key_stream_at(multiblock_ciphertext[begin..<end], plaintext[begin..<end], begin as uint64)
            }
            if not bytes::equal(generic_ciphertext, multiblock_ciphertext) {
                t.fatal("multiblock CTR's output does not match generic CTR's output")
            }
        })
    }
}

function extract_counters(block: cipher::Block, keystream: [byte]) -> [byte] {
    let block_size = block.block_size()
    let res = ([byte])::with_length(keystream.length())
    {
        let mutable i = 0
        while i < keystream.length() {
            block.decrypt(res[i..<i + block_size], keystream[i..<i + block_size])
            i += block_size
        }
    }
    return res
}
