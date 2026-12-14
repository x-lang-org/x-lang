// Copyright 2016 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/compress/flate/deflatefast.go
module flate

import math.bits

// TABLE_BITS is the number of bits used in the hash table.
const TABLE_BITS = 15

// TABLE_SIZE is the size of the hash table.
const TABLE_SIZE = 1 << TABLE_BITS

// HASH_LONG_BYTES is the number of bytes used for long table hashes.
const HASH_LONG_BYTES = 7

// BASE_MATCH_OFFSET is the smallest match offset.
const BASE_MATCH_OFFSET = 1

// BASE_MATCH_LENGTH is the smallest match length per RFC section 3.2.5.
const BASE_MATCH_LENGTH = 3

// MAX_MATCH_OFFSET is the largest match offset.
const MAX_MATCH_OFFSET = 1 << 15

// ALLOC_HISTORY is the size to preallocate for history.
const ALLOC_HISTORY = MAX_STORE_BLOCK_SIZE * 5

// BUFFER_RESET is the buffer offset at which the history is reset.
const BUFFER_RESET = (1 << 31) - ALLOC_HISTORY - MAX_STORE_BLOCK_SIZE - 1

// FastEnc is the interface implemented by the level 1-6 fast encoders.
interface FastEnc {
    private function encode(dst: &Tokens, src: [byte])
    private function reset()
}

// new_fast_enc returns a fastEnc encoder for the given compression level (1-6).
function new_fast_enc(level: integer) -> FastEnc {
    when level is {
        1 => {
            return &FastEncL1 { fast_gen: FastGen { cur: MAX_STORE_BLOCK_SIZE } }
        }
        2 => {
            return &FastEncL2 { fast_gen: FastGen { cur: MAX_STORE_BLOCK_SIZE } }
        }
        3 => {
            return &FastEncL3 { fast_gen: FastGen { cur: MAX_STORE_BLOCK_SIZE } }
        }
        4 => {
            return &FastEncL4 { fast_gen: FastGen { cur: MAX_STORE_BLOCK_SIZE } }
        }
        5 => {
            return &FastEncL5 { fast_gen: FastGen { cur: MAX_STORE_BLOCK_SIZE } }
        }
        6 => {
            return &FastEncL6 { fast_gen: FastGen { cur: MAX_STORE_BLOCK_SIZE } }
        }
        _ => {
            panic("invalid level specified")
        }
    }
}

// FastGen maintains the table for matches,
// and the previous byte block for level 1 and up.
// This is the generic implementation.
struct FastGen {
    hist: [byte],
    cur: int32,
}

// FastGen.add_block appends src to the history and returns the offset where src starts in e.hist.
function (mutable e: &FastGen).add_block(src: [byte]) -> int32 {
    if e.hist.length() + src.length() > e.hist.capacity() {
        if e.hist.capacity() == 0 {
            e.hist = ([byte])::with_capacity(ALLOC_HISTORY)
        } else {
            if e.hist.capacity() < MAX_MATCH_OFFSET * 2 {
                panic("unexpected buffer size")
            }
            let offset = (e.hist.length() as int32) - MAX_MATCH_OFFSET
            e.hist[0..<MAX_MATCH_OFFSET].copy_from(e.hist[offset..<offset + MAX_MATCH_OFFSET])
            e.cur += offset
            e.hist = e.hist[..<MAX_MATCH_OFFSET]
        }
    }
    let s = e.hist.length() as int32
    e.hist = e.hist.extend(src)
    return s
}

// FastGen.match_len_limited returns the match length between offsets s and t in src.
// The maximum length returned is maxMatchLength - 4.
// It is assumed that s > t, that t >= 0 and s < src.length().
function (e: &FastGen).match_len_limited(s: integer, t: integer, src: [byte]) -> int32 {
    let a = src[s..<min(s + MAX_MATCH_LENGTH - 4, src.length())]
    let b = src[t..]
    return match_len(a, b) as int32
}

// FastGen.match_len_long returns the match length between offsets s and t in src.
// It is assumed that s > t, that t >= 0 and s < src.length().
function (e: &FastGen).match_len_long(s: integer, t: integer, src: [byte]) -> int32 {
    return match_len(src[s..], src[t..]) as int32
}

// FastGen.reset resets the encoding table to prepare for a new compression stream.
function (mutable e: &FastGen).reset() {
    if e.hist.capacity() < ALLOC_HISTORY {
        e.hist = ([byte])::with_capacity(ALLOC_HISTORY)
    }
    if e.cur <= BUFFER_RESET {
        e.cur += MAX_MATCH_OFFSET + (e.hist.length() as int32)
    }
    e.hist = e.hist[..<0]
}

function (f: &FastGen).get_fast_gen() -> &FastGen {
    return f
}

// TableEntry stores the offset of a hash match in the input history.
struct TableEntry {
    offset: int32,
}

// TableEntryPrev stores the current and previous offsets for a hash entry.
struct TableEntryPrev {
    cur: TableEntry,
    prev: TableEntry,
}

const PRIME3BYTES = 506832829

const PRIME4BYTES = 2654435761

const PRIME5BYTES = 889523592379

const PRIME6BYTES = 227718039650203

const PRIME7BYTES = 58295818150454627

const PRIME8BYTES = 0xcf1bbcdcb7a56463

// hash_len returns a hash of the first n bytes of u, using b output bits.
// It expects 3 <= n <= 8; other values are treated as n == 4.
// The bit length b must be <= 32.
// b and n should be constants in speed-critical use.
function hash_len(u: uint64, b: uint8, n: uint8) -> uint32 {
    when n is {
        3 => {
            return (((u << 8) as uint32) * PRIME3BYTES) >> (32 - b)
        }
        5 => {
            return (((u << (64 - 40)) * PRIME5BYTES) >> (64 - b)) as uint32
        }
        6 => {
            return (((u << (64 - 48)) * PRIME6BYTES) >> (64 - b)) as uint32
        }
        7 => {
            return (((u << (64 - 56)) * PRIME7BYTES) >> (64 - b)) as uint32
        }
        8 => {
            return ((u * PRIME8BYTES) >> (64 - b)) as uint32
        }
        _ => {
            return ((u as uint32) * PRIME4BYTES) >> (32 - b)
        }
    }
}

// match_len returns the maximum common prefix length of a and b.
// a must be the shortest of the two.
function match_len(mutable a: [byte], mutable b: [byte]) -> integer {
    let mutable n: integer = 0
    let mutable left = a.length()
    while left >= 8 {
        let diff = load_le64(a, n) ^ load_le64(b, n)
        if diff != 0 {
            return n + (bits::trailing_zeros64(diff) >> 3)
        }
        n += 8
        left -= 8
    }
    a = a[n..]
    b = b[n..]
    b = b[..<a.length()]
    for i in 0..<a.length() {
        if a[i] != b[i] {
            break
        }
        n += 1
    }
    return n
}
