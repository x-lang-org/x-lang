// Copyright 2025 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/crypto/internal/entropy/v1.0.0/sha384.go
module entropy

import math.bits

let init_state: [uint64; 8] = [
    0xcbbb9d5dc1059ed8, 0x629a292a367cd507, 0x9159015a3070dd17, 0x152fecd8f70e5939,
    0x67332667ffc00b31, 0x8eb44a8768581511, 0xdb0c2e0d64f98fa7, 0x47b5481dbefa4fa4
]

export function sha384(p: &[byte; 1024]) -> [byte; 48] {
    let mutable h = init_state
    sha384_block(&h, p[0..<128] as &[byte; 128])
    sha384_block(&h, p[128..<256] as &[byte; 128])
    sha384_block(&h, p[256..<384] as &[byte; 128])
    sha384_block(&h, p[384..<512] as &[byte; 128])
    sha384_block(&h, p[512..<640] as &[byte; 128])
    sha384_block(&h, p[640..<768] as &[byte; 128])
    sha384_block(&h, p[768..<896] as &[byte; 128])
    sha384_block(&h, p[896..<1024] as &[byte; 128])
    let mutable padlen: [byte; 128] = ([byte; 128])::zero()
    padlen[0] = 0x80
    be_put_uint64(padlen[112 + 8..], 1024 * 8)
    sha384_block(&h, &padlen)
    return digest_bytes(&h)
}

export function testing_only_sha384(mutable p: [byte]) -> [byte; 48] {
    if p.length() == 1024 {
        return sha384(p as &[byte; 1024])
    }
    let mutable h = init_state
    let bit_len = (p.length() as uint64) * 8
    while p.length() >= 128 {
        sha384_block(&h, p[..<128] as &[byte; 128])
        p = p[128..]
    }
    let mutable final_block: [byte; 128] = ([byte; 128])::zero()
    final_block[..].copy_from(p)
    final_block[p.length()] = 0x80
    if p.length() >= 112 {
        sha384_block(&h, &final_block)
        final_block = ([byte; 128])::zero()
    }
    be_put_uint64(final_block[112 + 8..], bit_len)
    sha384_block(&h, &final_block)
    return digest_bytes(&h)
}

function digest_bytes(h: &[uint64; 8]) -> [byte; 48] {
    let digest: [byte; 48] = ([byte; 48])::zero()
    be_put_uint64(digest[0..], h[0])
    be_put_uint64(digest[8..], h[1])
    be_put_uint64(digest[16..], h[2])
    be_put_uint64(digest[24..], h[3])
    be_put_uint64(digest[32..], h[4])
    be_put_uint64(digest[40..], h[5])
    return digest
}

let k: [uint64; 80] = [
    0x428a2f98d728ae22, 0x7137449123ef65cd, 0xb5c0fbcfec4d3b2f, 0xe9b5dba58189dbbc,
    0x3956c25bf348b538, 0x59f111f1b605d019, 0x923f82a4af194f9b, 0xab1c5ed5da6d8118,
    0xd807aa98a3030242, 0x12835b0145706fbe, 0x243185be4ee4b28c, 0x550c7dc3d5ffb4e2,
    0x72be5d74f27b896f, 0x80deb1fe3b1696b1, 0x9bdc06a725c71235, 0xc19bf174cf692694,
    0xe49b69c19ef14ad2, 0xefbe4786384f25e3, 0x0fc19dc68b8cd5b5, 0x240ca1cc77ac9c65,
    0x2de92c6f592b0275, 0x4a7484aa6ea6e483, 0x5cb0a9dcbd41fbd4, 0x76f988da831153b5,
    0x983e5152ee66dfab, 0xa831c66d2db43210, 0xb00327c898fb213f, 0xbf597fc7beef0ee4,
    0xc6e00bf33da88fc2, 0xd5a79147930aa725, 0x06ca6351e003826f, 0x142929670a0e6e70,
    0x27b70a8546d22ffc, 0x2e1b21385c26c926, 0x4d2c6dfc5ac42aed, 0x53380d139d95b3df,
    0x650a73548baf63de, 0x766a0abb3c77b2a8, 0x81c2c92e47edaee6, 0x92722c851482353b,
    0xa2bfe8a14cf10364, 0xa81a664bbc423001, 0xc24b8b70d0f89791, 0xc76c51a30654be30,
    0xd192e819d6ef5218, 0xd69906245565a910, 0xf40e35855771202a, 0x106aa07032bbd1b8,
    0x19a4c116b8d2d0c8, 0x1e376c085141ab53, 0x2748774cdf8eeb99, 0x34b0bcb5e19b48a8,
    0x391c0cb3c5c95a63, 0x4ed8aa4ae3418acb, 0x5b9cca4f7763e373, 0x682e6ff3d6b2b8a3,
    0x748f82ee5defb2fc, 0x78a5636f43172f60, 0x84c87814a1f0ab72, 0x8cc702081a6439ec,
    0x90befffa23631e28, 0xa4506cebde82bde9, 0xbef9a3f7b2c67915, 0xc67178f2e372532b,
    0xca273eceea26619c, 0xd186b8c721c0c207, 0xeada7dd6cde0eb1e, 0xf57d4f7fee6ed178,
    0x06f067aa72176fba, 0x0a637dc5a2c898a6, 0x113f9804bef90dae, 0x1b710b35131c471b,
    0x28db77f523047d84, 0x32caab7b40c72493, 0x3c9ebe0a15c9bebc, 0x431d67c49c100d4c,
    0x4cc5d4becb3e42b6, 0x597f299cfc657e2a, 0x5fcb6fab3ad6faec, 0x6c44198c4a475817
]

function sha384_block(mutable dh: &[uint64; 8], p: &[byte; 128]) {
    let mutable w: [uint64; 80] = ([uint64; 80])::zero()
    for i in 0..<80 {
        if i < 16 {
            w[i] = be_uint64(p[i * 8..])
        } else {
            let v1 = w[i - 2]
            let t1 = bits::rotate_left64(v1, -19) ^ bits::rotate_left64(v1, -61) ^ (v1 >> 6)
            let v2 = w[i - 15]
            let t2 = bits::rotate_left64(v2, -1) ^ bits::rotate_left64(v2, -8) ^ (v2 >> 7)
            w[i] = t1 + w[i - 7] + t2 + w[i - 16]
        }
    }
    let mutable a = dh[0]
    let mutable b = dh[1]
    let mutable c = dh[2]
    let mutable d = dh[3]
    let mutable e = dh[4]
    let mutable f = dh[5]
    let mutable g = dh[6]
    let mutable h = dh[7]
    for i in 0..<80 {
        let t1 = h + (bits::rotate_left64(e, -14) ^ bits::rotate_left64(e, -18) ^ bits::rotate_left64(e, -41)) + ((e & f) ^ (~e & g)) + k[i] + w[i]
        let t2 = (bits::rotate_left64(a, -28) ^ bits::rotate_left64(a, -34) ^ bits::rotate_left64(a, -39)) + ((a & b) ^ (a & c) ^ (b & c))
        h = g
        g = f
        f = e
        e = d + t1
        d = c
        c = b
        b = a
        a = t1 + t2
    }
    dh[0] += a
    dh[1] += b
    dh[2] += c
    dh[3] += d
    dh[4] += e
    dh[5] += f
    dh[6] += g
    dh[7] += h
}

function be_uint64(b: [byte]) -> uint64 {
    _ = b[7]
    return (b[7] as uint64) | ((b[6] as uint64) << 8) | ((b[5] as uint64) << 16) | ((b[4] as uint64) << 24) | ((b[3] as uint64) << 32) | ((b[2] as uint64) << 40) | ((b[1] as uint64) << 48) | ((b[0] as uint64) << 56)
}

function be_put_uint64(mutable b: [byte], v: uint64) {
    _ = b[7]
    b[0] = (v >> 56) as byte
    b[1] = (v >> 48) as byte
    b[2] = (v >> 40) as byte
    b[3] = (v >> 32) as byte
    b[4] = (v >> 24) as byte
    b[5] = (v >> 16) as byte
    b[6] = (v >> 8) as byte
    b[7] = v as byte
}
