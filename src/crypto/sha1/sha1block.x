// Copyright 2009 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/crypto/sha1/sha1block.go
module sha1

import math.bits
import unsafe as _

const K0 = 0x5A827999

const K1 = 0x6ED9EBA1

const K2 = 0x8F1BBCDC

const K3 = 0xCA62C1D6

//go:linkname block_generic crypto/sha1.blockGeneric
// block_generic is a portable, pure Go version of the SHA-1 block step.
// It's used by sha1block_generic.go and tests.
function block_generic(mutable dig: &Digest, mutable p: [byte]) {
    let mutable w: [uint32; 16] = ([uint32; 16])::zero()
    let mutable h0 = dig.h[0]
    let mutable h1 = dig.h[1]
    let mutable h2 = dig.h[2]
    let mutable h3 = dig.h[3]
    let mutable h4 = dig.h[4]
    while p.length() >= CHUNK {
        {
            let mutable i = 0
            while i < 16 {
                let j = i * 4
                w[i] = ((p[j] as uint32) << 24) | ((p[j + 1] as uint32) << 16) | ((p[j + 2] as uint32) << 8) | (p[j + 3] as uint32)
                i += 1
            }
        }
        let mutable a = h0
        let mutable b = h1
        let mutable c = h2
        let mutable d = h3
        let mutable e = h4
        let mutable i = 0
        while i < 16 {
            let f = (b & c) | (~b & d)
            let t = bits::rotate_left32(a, 5) + f + e + w[i & 0xf] + K0
            (a, b, c, d, e) = (t, a, bits::rotate_left32(b, 30), c, d)
            i += 1
        }
        while i < 20 {
            let tmp = w[(i - 3) & 0xf] ^ w[(i - 8) & 0xf] ^ w[(i - 14) & 0xf] ^ w[i & 0xf]
            w[i & 0xf] = bits::rotate_left32(tmp, 1)
            let f = (b & c) | (~b & d)
            let t = bits::rotate_left32(a, 5) + f + e + w[i & 0xf] + K0
            (a, b, c, d, e) = (t, a, bits::rotate_left32(b, 30), c, d)
            i += 1
        }
        while i < 40 {
            let tmp = w[(i - 3) & 0xf] ^ w[(i - 8) & 0xf] ^ w[(i - 14) & 0xf] ^ w[i & 0xf]
            w[i & 0xf] = bits::rotate_left32(tmp, 1)
            let f = b ^ c ^ d
            let t = bits::rotate_left32(a, 5) + f + e + w[i & 0xf] + K1
            (a, b, c, d, e) = (t, a, bits::rotate_left32(b, 30), c, d)
            i += 1
        }
        while i < 60 {
            let tmp = w[(i - 3) & 0xf] ^ w[(i - 8) & 0xf] ^ w[(i - 14) & 0xf] ^ w[i & 0xf]
            w[i & 0xf] = bits::rotate_left32(tmp, 1)
            let f = ((b | c) & d) | (b & c)
            let t = bits::rotate_left32(a, 5) + f + e + w[i & 0xf] + K2
            (a, b, c, d, e) = (t, a, bits::rotate_left32(b, 30), c, d)
            i += 1
        }
        while i < 80 {
            let tmp = w[(i - 3) & 0xf] ^ w[(i - 8) & 0xf] ^ w[(i - 14) & 0xf] ^ w[i & 0xf]
            w[i & 0xf] = bits::rotate_left32(tmp, 1)
            let f = b ^ c ^ d
            let t = bits::rotate_left32(a, 5) + f + e + w[i & 0xf] + K3
            (a, b, c, d, e) = (t, a, bits::rotate_left32(b, 30), c, d)
            i += 1
        }
        h0 += a
        h1 += b
        h2 += c
        h3 += d
        h4 += e
        p = p[CHUNK..]
    }
    (dig.h[0], dig.h[1], dig.h[2], dig.h[3], dig.h[4]) = (h0, h1, h2, h3, h4)
}
