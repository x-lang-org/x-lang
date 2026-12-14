// Copyright 2026 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/compress/flate/load_store.go
module flate

interface Indexer = integer | int8 | int16 | int32 | int64 | uint | uint8 | uint16 | uint32 | uint64

// load_le8 will load from b at index i.
function load_le8<I: Indexer>(b: [byte], i: I) -> byte {
    return b[i]
}

// load_le32 will load from b at index i.
function load_le32<I: Indexer>(mutable b: [byte], i: I) -> uint32 {
    b = b[i..<i + 4]
    return (b[0] as uint32) | ((b[1] as uint32) << 8) | ((b[2] as uint32) << 16) | ((b[3] as uint32) << 24)
}

// load_le64 will load from b at index i.
function load_le64<I: Indexer>(mutable b: [byte], i: I) -> uint64 {
    b = b[i..<i + 8]
    return (b[0] as uint64) | ((b[1] as uint64) << 8) | ((b[2] as uint64) << 16) | ((b[3] as uint64) << 24) | ((b[4] as uint64) << 32) | ((b[5] as uint64) << 40) | ((b[6] as uint64) << 48) | ((b[7] as uint64) << 56)
}

// store_le64 will store v at start of b.
function store_le64(mutable b: [byte], v: uint64) {
    _ = b[7]
    b[0] = v as byte
    b[1] = (v >> 8) as byte
    b[2] = (v >> 16) as byte
    b[3] = (v >> 24) as byte
    b[4] = (v >> 32) as byte
    b[5] = (v >> 40) as byte
    b[6] = (v >> 48) as byte
    b[7] = (v >> 56) as byte
}
