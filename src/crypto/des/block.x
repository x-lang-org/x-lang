// Copyright 2011 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/crypto/des/block.go
module des

import internal.byteorder
import sync

function crypt_block(subkeys: [uint64], dst: [byte], src: [byte], decrypt: boolean) {
    let mutable b = byteorder::be_uint64(src)
    b = permute_initial_block(b)
    let mutable left = (b >> 32) as uint32
    let mutable right = b as uint32
    left = (left << 1) | (left >> 31)
    right = (right << 1) | (right >> 31)
    if decrypt {
        {
            let mutable i = 0
            while i < 8 {
                (left, right) = feistel(left, right, subkeys[15 - 2 * i], subkeys[15 - (2 * i + 1)])
                i += 1
            }
        }
    } else {
        {
            let mutable i = 0
            while i < 8 {
                (left, right) = feistel(left, right, subkeys[2 * i], subkeys[2 * i + 1])
                i += 1
            }
        }
    }
    left = (left << 31) | (left >> 1)
    right = (right << 31) | (right >> 1)
    let pre_output = ((right as uint64) << 32) | (left as uint64)
    byteorder::be_put_uint64(dst, permute_final_block(pre_output))
}

// DES Feistel function. feistelBox must be initialized via
// feistelBoxOnce.Do(initFeistelBox) first.
function feistel(mutable l: uint32, mutable r: uint32, k0: uint64, k1: uint64) -> (uint32, uint32) {
    let mutable t: uint32 = 0
    t = r ^ ((k0 >> 32) as uint32)
    l ^= feistel_box[7][t & 0x3f] ^ feistel_box[5][(t >> 8) & 0x3f] ^ feistel_box[3][(t >> 16) & 0x3f] ^ feistel_box[1][(t >> 24) & 0x3f]
    t = ((r << 28) | (r >> 4)) ^ (k0 as uint32)
    l ^= feistel_box[6][t & 0x3f] ^ feistel_box[4][(t >> 8) & 0x3f] ^ feistel_box[2][(t >> 16) & 0x3f] ^ feistel_box[0][(t >> 24) & 0x3f]
    t = l ^ ((k1 >> 32) as uint32)
    r ^= feistel_box[7][t & 0x3f] ^ feistel_box[5][(t >> 8) & 0x3f] ^ feistel_box[3][(t >> 16) & 0x3f] ^ feistel_box[1][(t >> 24) & 0x3f]
    t = ((l << 28) | (l >> 4)) ^ (k1 as uint32)
    r ^= feistel_box[6][t & 0x3f] ^ feistel_box[4][(t >> 8) & 0x3f] ^ feistel_box[2][(t >> 16) & 0x3f] ^ feistel_box[0][(t >> 24) & 0x3f]
    return (l, r)
}

// feistelBox[s][16*i+j] contains the output of permutationFunction
// for sBoxes[s][i][j] << 4*(7-s)
let mutable feistel_box: [[uint32; 64]; 8] = ([[uint32; 64]; 8])::zero()

let mutable feistel_box_once = sync::Once {}

// general purpose function to perform DES block permutations.
function permute_block(src: uint64, permutation: [uint8]) -> uint64 {
    let mutable block: uint64 = 0
    for (position, n) in permutation {
        let bit = (src >> n) & 1
        block |= bit << ((permutation.length() - 1 - position) as uint)
    }
    return block
}

function init_feistel_box() {
    for s in 0..<s_boxes.length() {
        {
            let mutable i = 0
            while i < 4 {
                {
                    let mutable j = 0
                    while j < 16 {
                        let mutable f = (s_boxes[s][i][j] as uint64) << (4 * (7 - (s as uint)))
                        f = permute_block(f, permutation_function[..])
                        let row = (((i & 2) << 4) | (i & 1)) as uint8
                        let col = (j << 1) as uint8
                        let t = row | col
                        f = (f << 1) | (f >> 31)
                        feistel_box[s][t] = f as uint32
                        j += 1
                    }
                }
                i += 1
            }
        }
    }
}

// permute_initial_block is equivalent to the permutation defined
// by initialPermutation.
function permute_initial_block(mutable block: uint64) -> uint64 {
    let mutable b1 = block >> 48
    let mutable b2 = block << 48
    block ^= b1 ^ b2 ^ (b1 << 48) ^ (b2 >> 48)
    b1 = (block >> 32) & 0xff00ff
    b2 = block & 0xff00ff00
    block ^= (b1 << 32) ^ b2 ^ (b1 << 8) ^ (b2 << 24)
    b1 = block & 0x0f0f00000f0f0000
    b2 = block & 0x0000f0f00000f0f0
    block ^= b1 ^ b2 ^ (b1 >> 12) ^ (b2 << 12)
    b1 = block & 0x3300330033003300
    b2 = block & 0x00cc00cc00cc00cc
    block ^= b1 ^ b2 ^ (b1 >> 6) ^ (b2 << 6)
    b1 = block & 0xaaaaaaaa55555555
    block ^= b1 ^ (b1 >> 33) ^ (b1 << 33)
    return block
}

// permute_final_block is equivalent to the permutation defined
// by finalPermutation.
function permute_final_block(mutable block: uint64) -> uint64 {
    let mutable b1 = block & 0xaaaaaaaa55555555
    block ^= b1 ^ (b1 >> 33) ^ (b1 << 33)
    b1 = block & 0x3300330033003300
    let mutable b2 = block & 0x00cc00cc00cc00cc
    block ^= b1 ^ b2 ^ (b1 >> 6) ^ (b2 << 6)
    b1 = block & 0x0f0f00000f0f0000
    b2 = block & 0x0000f0f00000f0f0
    block ^= b1 ^ b2 ^ (b1 >> 12) ^ (b2 << 12)
    b1 = (block >> 32) & 0xff00ff
    b2 = block & 0xff00ff00
    block ^= (b1 << 32) ^ b2 ^ (b1 << 8) ^ (b2 << 24)
    b1 = block >> 48
    b2 = block << 48
    block ^= b1 ^ b2 ^ (b1 << 48) ^ (b2 >> 48)
    return block
}

// creates 16 28-bit blocks rotated according
// to the rotation schedule.
function ks_rotate(in: uint32) -> [uint32] {
    let mutable out: [uint32] = nil
    out = ([uint32])::with_length(16)
    let mutable last = in
    {
        let mutable i = 0
        while i < 16 {
            let left = (last << (4 + ks_rotations[i])) >> 4
            let right = (last << 4) >> (32 - ks_rotations[i])
            out[i] = left | right
            last = out[i]
            i += 1
        }
    }
    return out
}

// creates 16 56-bit subkeys from the original key.
function (mutable c: &DesCipher).generate_subkeys(key_bytes: [byte]) {
    feistel_box_once.do(init_feistel_box)
    let key = byteorder::be_uint64(key_bytes)
    let permuted_key = permute_block(key, permuted_choice1[..])
    let left_rotations = ks_rotate((permuted_key >> 28) as uint32)
    let right_rotations = ks_rotate(((permuted_key << 4) as uint32) >> 4)
    {
        let mutable i = 0
        while i < 16 {
            let pc2_input = ((left_rotations[i] as uint64) << 28) | (right_rotations[i] as uint64)
            c.subkeys[i] = unpack(permute_block(pc2_input, permuted_choice2[..]))
            i += 1
        }
    }
}

// Expand 48-bit input to 64-bit, with each 6-bit block padded by extra two bits at the top.
// By doing so, we can have the input blocks (four bits each), and the key blocks (six bits each) well-aligned without
// extra shifts/rotations for alignments.
function unpack(x: uint64) -> uint64 {
    return (((x >> (6 * 1)) & 0xff) << (8 * 0)) | (((x >> (6 * 3)) & 0xff) << (8 * 1)) | (((x >> (6 * 5)) & 0xff) << (8 * 2)) | (((x >> (6 * 7)) & 0xff) << (8 * 3)) | (((x >> (6 * 0)) & 0xff) << (8 * 4)) | (((x >> (6 * 2)) & 0xff) << (8 * 5)) | (((x >> (6 * 4)) & 0xff) << (8 * 6)) | (((x >> (6 * 6)) & 0xff) << (8 * 7))
}
