// Copyright 2023 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/internal/zstd/xxhash.go
module zstd

import encoding.binary
import math.bits

const XXH_PRIME64C1 = 0x9e3779b185ebca87

const XXH_PRIME64C2 = 0xc2b2ae3d27d4eb4f

const XXH_PRIME64C3 = 0x165667b19e3779f9

const XXH_PRIME64C4 = 0x85ebca77c2b2ae63

const XXH_PRIME64C5 = 0x27d4eb2f165667c5

// Xxhash64 is the state of a xxHash-64 checksum.
struct Xxhash64 {
    len: uint64,
    v: [uint64; 4],
    buf: [byte; 32],
    cnt: integer,
}

// Xxhash64.reset discards the current state and prepares to compute a new hash.
// We assume a seed of 0 since that is what zstd uses.
function (mutable xh: &Xxhash64).reset() {
    xh.len = 0
    xh.v[0] = XXH_PRIME64C1
    xh.v[0] += XXH_PRIME64C2
    xh.v[1] = XXH_PRIME64C2
    xh.v[2] = 0
    xh.v[3] = XXH_PRIME64C1
    xh.v[3] = -xh.v[3]
    xh.buf[..].clear()
    xh.cnt = 0
}

// Xxhash64.update adds a buffer to the has.
function (mutable xh: &Xxhash64).update(mutable b: [byte]) {
    xh.len += b.length() as uint64
    if xh.cnt + b.length() < xh.buf.length() {
        xh.buf[xh.cnt..].copy_from(b)
        xh.cnt += b.length()
        return
    }
    if xh.cnt > 0 {
        let n = xh.buf[xh.cnt..].copy_from(b)
        b = b[n..]
        xh.v[0] = xh.round(xh.v[0], binary::little_endian.uint64(xh.buf[..]))
        xh.v[1] = xh.round(xh.v[1], binary::little_endian.uint64(xh.buf[8..]))
        xh.v[2] = xh.round(xh.v[2], binary::little_endian.uint64(xh.buf[16..]))
        xh.v[3] = xh.round(xh.v[3], binary::little_endian.uint64(xh.buf[24..]))
        xh.cnt = 0
    }
    while b.length() >= 32 {
        xh.v[0] = xh.round(xh.v[0], binary::little_endian.uint64(b))
        xh.v[1] = xh.round(xh.v[1], binary::little_endian.uint64(b[8..]))
        xh.v[2] = xh.round(xh.v[2], binary::little_endian.uint64(b[16..]))
        xh.v[3] = xh.round(xh.v[3], binary::little_endian.uint64(b[24..]))
        b = b[32..]
    }
    if b.length() > 0 {
        xh.buf[..].copy_from(b)
        xh.cnt = b.length()
    }
}

// Xxhash64.digest returns the final hash value.
function (mutable xh: &Xxhash64).digest() -> uint64 {
    let mutable h64: uint64 = 0
    if xh.len < 32 {
        h64 = xh.v[2] + XXH_PRIME64C5
    } else {
        h64 = bits::rotate_left64(xh.v[0], 1) + bits::rotate_left64(xh.v[1], 7) + bits::rotate_left64(xh.v[2], 12) + bits::rotate_left64(xh.v[3], 18)
        h64 = xh.merge_round(h64, xh.v[0])
        h64 = xh.merge_round(h64, xh.v[1])
        h64 = xh.merge_round(h64, xh.v[2])
        h64 = xh.merge_round(h64, xh.v[3])
    }
    h64 += xh.len
    let mutable len = xh.len
    len &= 31
    let mutable buf = xh.buf[..]
    while len >= 8 {
        let k1 = xh.round(0, binary::little_endian.uint64(buf))
        buf = buf[8..]
        h64 ^= k1
        h64 = bits::rotate_left64(h64, 27) * XXH_PRIME64C1 + XXH_PRIME64C4
        len -= 8
    }
    if len >= 4 {
        h64 ^= (binary::little_endian.uint32(buf) as uint64) * XXH_PRIME64C1
        buf = buf[4..]
        h64 = bits::rotate_left64(h64, 23) * XXH_PRIME64C2 + XXH_PRIME64C3
        len -= 4
    }
    while len > 0 {
        h64 ^= (buf[0] as uint64) * XXH_PRIME64C5
        buf = buf[1..]
        h64 = bits::rotate_left64(h64, 11) * XXH_PRIME64C1
        len -= 1
    }
    h64 ^= h64 >> 33
    h64 *= XXH_PRIME64C2
    h64 ^= h64 >> 29
    h64 *= XXH_PRIME64C3
    h64 ^= h64 >> 32
    return h64
}

// Xxhash64.round updates a value.
function (xh: &Xxhash64).round(mutable v: uint64, n: uint64) -> uint64 {
    v += n * XXH_PRIME64C2
    v = bits::rotate_left64(v, 31)
    v *= XXH_PRIME64C1
    return v
}

// Xxhash64.merge_round updates a value in the final round.
function (mutable xh: &Xxhash64).merge_round(mutable v: uint64, mutable n: uint64) -> uint64 {
    n = xh.round(0, n)
    v ^= n
    v = v * XXH_PRIME64C1 + XXH_PRIME64C4
    return v
}
