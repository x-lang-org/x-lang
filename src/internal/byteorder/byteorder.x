// Copyright 2024 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// Package byteorder provides functions for decoding and encoding
// little and big endian integer types from/to byte slices.

// Translated from go1.27.5 src/internal/byteorder/byteorder.go
module byteorder

export function le_uint16(b: [byte]) -> uint16 {
    _ = b[1]
    return (b[0] as uint16) | ((b[1] as uint16) << 8)
}

export function le_put_uint16(mutable b: [byte], v: uint16) {
    _ = b[1]
    b[0] = v as byte
    b[1] = (v >> 8) as byte
}

export function le_append_uint16(b: [byte], v: uint16) -> [byte] {
    return b.appending_all([v as byte, (v >> 8) as byte])
}

export function le_uint32(b: [byte]) -> uint32 {
    _ = b[3]
    return (b[0] as uint32) | ((b[1] as uint32) << 8) | ((b[2] as uint32) << 16) | ((b[3] as uint32) << 24)
}

export function le_put_uint32(mutable b: [byte], v: uint32) {
    _ = b[3]
    b[0] = v as byte
    b[1] = (v >> 8) as byte
    b[2] = (v >> 16) as byte
    b[3] = (v >> 24) as byte
}

export function le_append_uint32(b: [byte], v: uint32) -> [byte] {
    return b.appending_all([v as byte, (v >> 8) as byte, (v >> 16) as byte, (v >> 24) as byte])
}

export function le_uint64(b: [byte]) -> uint64 {
    _ = b[7]
    return (b[0] as uint64) | ((b[1] as uint64) << 8) | ((b[2] as uint64) << 16) | ((b[3] as uint64) << 24) | ((b[4] as uint64) << 32) | ((b[5] as uint64) << 40) | ((b[6] as uint64) << 48) | ((b[7] as uint64) << 56)
}

export function le_put_uint64(mutable b: [byte], v: uint64) {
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

export function le_append_uint64(b: [byte], v: uint64) -> [byte] {
    return b.appending_all([
        v as byte, (v >> 8) as byte, (v >> 16) as byte, (v >> 24) as byte, (v >> 32) as byte,
        (v >> 40) as byte, (v >> 48) as byte, (v >> 56) as byte
    ])
}

export function be_uint16(b: [byte]) -> uint16 {
    _ = b[1]
    return (b[1] as uint16) | ((b[0] as uint16) << 8)
}

export function be_put_uint16(mutable b: [byte], v: uint16) {
    _ = b[1]
    b[0] = (v >> 8) as byte
    b[1] = v as byte
}

export function be_append_uint16(b: [byte], v: uint16) -> [byte] {
    return b.appending_all([(v >> 8) as byte, v as byte])
}

export function be_uint32(b: [byte]) -> uint32 {
    _ = b[3]
    return (b[3] as uint32) | ((b[2] as uint32) << 8) | ((b[1] as uint32) << 16) | ((b[0] as uint32) << 24)
}

export function be_put_uint32(mutable b: [byte], v: uint32) {
    _ = b[3]
    b[0] = (v >> 24) as byte
    b[1] = (v >> 16) as byte
    b[2] = (v >> 8) as byte
    b[3] = v as byte
}

export function be_append_uint32(b: [byte], v: uint32) -> [byte] {
    return b.appending_all([(v >> 24) as byte, (v >> 16) as byte, (v >> 8) as byte, v as byte])
}

export function be_uint64(b: [byte]) -> uint64 {
    _ = b[7]
    return (b[7] as uint64) | ((b[6] as uint64) << 8) | ((b[5] as uint64) << 16) | ((b[4] as uint64) << 24) | ((b[3] as uint64) << 32) | ((b[2] as uint64) << 40) | ((b[1] as uint64) << 48) | ((b[0] as uint64) << 56)
}

export function be_put_uint64(mutable b: [byte], v: uint64) {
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

export function be_append_uint64(b: [byte], v: uint64) -> [byte] {
    return b.appending_all([
        (v >> 56) as byte, (v >> 48) as byte, (v >> 40) as byte, (v >> 32) as byte,
        (v >> 24) as byte, (v >> 16) as byte, (v >> 8) as byte, v as byte
    ])
}
