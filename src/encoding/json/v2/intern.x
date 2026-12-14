// Copyright 2022 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
//go:build goexperiment.jsonv2

// Translated from go1.27.5 src/encoding/json/v2/intern.go
module json

import encoding.binary
import math.bits

// StringCache is a cache for strings converted from a [byte].
alias StringCache = [string; 256]

// make_string returns the string form of b.
// It returns a pre-allocated string from c if present, otherwise
// it allocates a new string, inserts it into the cache, and returns it.
function make_string(mutable c: &StringCache, b: [byte]) -> string {
    const MIN_CACHED_LEN = 2
    const MAX_CACHED_LEN = 256
    if c == nil or b.length() < MIN_CACHED_LEN or b.length() > MAX_CACHED_LEN {
        return b as string
    }
    let mutable h: uint32 = 0
    when {
        b.length() >= 8 => {
            let lo = binary::little_endian.uint64(b[..<8])
            let hi = binary::little_endian.uint64(b[b.length() - 8..])
            h = hash64(lo as uint32, (lo >> 32) as uint32) ^ hash64(hi as uint32, (hi >> 32) as uint32)
        }
        b.length() >= 4 => {
            let lo = binary::little_endian.uint32(b[..<4])
            let hi = binary::little_endian.uint32(b[b.length() - 4..])
            h = hash64(lo, hi)
        }
        b.length() >= 2 => {
            let lo = binary::little_endian.uint16(b[..<2])
            let hi = binary::little_endian.uint16(b[b.length() - 2..])
            h = hash64(lo as uint32, hi as uint32)
        }
    }
    let i = h % ((*c).length() as uint32)
    {
        let s = (*c)[i]
        if s == b as string {
            return s
        }
    }
    let s = b as string
    (*c)[i] = s
    return s
}

// hash64 returns the hash of two uint32s as a single uint32.
function hash64(lo: uint32, hi: uint32) -> uint32 {
    const PRIME1 = 0x9e3779b1
    const PRIME2 = 0x85ebca77
    const PRIME3 = 0xc2b2ae3d
    const PRIME4 = 0x27d4eb2f
    const PRIME5 = 0x165667b1
    let mutable h = PRIME5 + (8 as uint32)
    h += lo * PRIME3
    h = bits::rotate_left32(h, 17) * PRIME4
    h += hi * PRIME3
    h = bits::rotate_left32(h, 17) * PRIME4
    // Skip final mix (avalanche) step of XXH32 for performance reasons.
    // Empirical testing shows that the improvements in unbiased distribution
    // do not outweigh the extra cost in computational complexity.
    const AVALANCHE = false
    if AVALANCHE {
        h ^= h >> 15
        h *= PRIME2
        h ^= h >> 13
        h *= PRIME3
        h ^= h >> 16
    }
    return h
}
