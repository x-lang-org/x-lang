// Copyright 2023 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// Package quicwire encodes and decode QUIC/HTTP3 wire encoding types,
// particularly variable-length integers.

// Translated from go1.27.5 src/vendor/golang.org/x/net/internal/quic/quicwire/wire.go
module quicwire

import encoding.binary

export const MAX_VARINT_SIZE = 8

export const MAX_VARINT = (1 << 62) - 1

// consume_varint parses a variable-length integer, reporting its length.
// It returns a negative length upon an error.
// https://www.rfc-editor.org/rfc/rfc9000.html#section-16
export function consume_varint(b: [byte]) -> (uint64, integer) {
    if b.length() < 1 {
        return (0, -1)
    }
    let b0 = b[0] & 0x3f
    when b[0] >> 6 is {
        0 => {
            return (b0 as uint64, 1)
        }
        1 => {
            if b.length() < 2 {
                return (0, -1)
            }
            return (((b0 as uint64) << 8) | (b[1] as uint64), 2)
        }
        2 => {
            if b.length() < 4 {
                return (0, -1)
            }
            return (((b0 as uint64) << 24) | ((b[1] as uint64) << 16) | ((b[2] as uint64) << 8) | (b[3] as uint64), 4)
        }
        3 => {
            if b.length() < 8 {
                return (0, -1)
            }
            return (((b0 as uint64) << 56) | ((b[1] as uint64) << 48) | ((b[2] as uint64) << 40) | ((b[3] as uint64) << 32) | ((b[4] as uint64) << 24) | ((b[5] as uint64) << 16) | ((b[6] as uint64) << 8) | (b[7] as uint64), 8)
        }
    }
    return (0, -1)
}

// consume_varint_int64 parses a variable-length integer as an int64.
export function consume_varint_int64(b: [byte]) -> (int64, integer) {
    let mutable n: integer = 0
    let mutable u: uint64 = 0
    (u, n) = consume_varint(b)
    return (u as int64, n)
}

// append_varint appends a variable-length integer to b.
// https://www.rfc-editor.org/rfc/rfc9000.html#section-16
export function append_varint(b: [byte], v: uint64) -> [byte] {
    when {
        v <= 63 => {
            return b.appending(v as byte)
        }
        v <= 16383 => {
            return b.appending_all([(1 << 6) | ((v >> 8) as byte), v as byte])
        }
        v <= 1073741823 => {
            return b.appending_all([(2 << 6) | ((v >> 24) as byte), (v >> 16) as byte, (v >> 8) as byte, v as byte])
        }
        v <= 4611686018427387903 => {
            return b.appending_all([
                (3 << 6) | ((v >> 56) as byte), (v >> 48) as byte, (v >> 40) as byte, (v >> 32) as byte,
                (v >> 24) as byte, (v >> 16) as byte, (v >> 8) as byte, v as byte
            ])
        }
        _ => {
            panic("varint too large")
        }
    }
}

// size_varint returns the size of the variable-length integer encoding of f.
export function size_varint(v: uint64) -> integer {
    when {
        v <= 63 => {
            return 1
        }
        v <= 16383 => {
            return 2
        }
        v <= 1073741823 => {
            return 4
        }
        v <= 4611686018427387903 => {
            return 8
        }
        _ => {
            panic("varint too large")
        }
    }
}

// consume_uint32 parses a 32-bit fixed-length, big-endian integer, reporting its length.
// It returns a negative length upon an error.
export function consume_uint32(b: [byte]) -> (uint32, integer) {
    if b.length() < 4 {
        return (0, -1)
    }
    return (binary::big_endian.uint32(b), 4)
}

// consume_uint64 parses a 64-bit fixed-length, big-endian integer, reporting its length.
// It returns a negative length upon an error.
export function consume_uint64(b: [byte]) -> (uint64, integer) {
    if b.length() < 8 {
        return (0, -1)
    }
    return (binary::big_endian.uint64(b), 8)
}

// consume_uint8_bytes parses a sequence of bytes prefixed with an 8-bit length,
// reporting the total number of bytes consumed.
// It returns a negative length upon an error.
export function consume_uint8_bytes(b: [byte]) -> ([byte], integer) {
    if b.length() < 1 {
        return (nil, -1)
    }
    let size = b[0] as integer
    const N = 1
    if size > b[N..].length() {
        return (nil, -1)
    }
    return (b[N..][..<size], size + N)
}

// append_uint8_bytes appends a sequence of bytes prefixed by an 8-bit length.
export function append_uint8_bytes(mutable b: [byte], v: [byte]) -> [byte] {
    if v.length() > 0xff {
        panic("uint8-prefixed bytes too large")
    }
    b = b.appending(v.length() as uint8)
    b = b.extend(v)
    return b
}

// consume_varint_bytes parses a sequence of bytes preceded by a variable-length integer length,
// reporting the total number of bytes consumed.
// It returns a negative length upon an error.
export function consume_varint_bytes(b: [byte]) -> ([byte], integer) {
    let (size, n) = consume_varint(b)
    if n < 0 {
        return (nil, -1)
    }
    if size > b[n..].length() as uint64 {
        return (nil, -1)
    }
    return (b[n..][..<size], (size as integer) + n)
}

// append_varint_bytes appends a sequence of bytes prefixed by a variable-length integer length.
export function append_varint_bytes(mutable b: [byte], v: [byte]) -> [byte] {
    b = append_varint(b, v.length() as uint64)
    b = b.extend(v)
    return b
}
