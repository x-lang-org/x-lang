// Copyright 2024 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.3 — src/crypto/internal/fips140deps/byteorder/byteorder.x
module byteorder

import internal.byteorder

export function le_uint16(b: [byte]) -> uint16 {
    return byteorder::le_uint16(b)
}

export function be_uint32(b: [byte]) -> uint32 {
    return byteorder::be_uint32(b)
}

export function be_uint64(b: [byte]) -> uint64 {
    return byteorder::be_uint64(b)
}

export function le_uint64(b: [byte]) -> uint64 {
    return byteorder::le_uint64(b)
}

export function be_put_uint16(b: [byte], v: uint16) {
    byteorder::be_put_uint16(b, v)
}

export function be_put_uint32(b: [byte], v: uint32) {
    byteorder::be_put_uint32(b, v)
}

export function be_put_uint64(b: [byte], v: uint64) {
    byteorder::be_put_uint64(b, v)
}

export function le_put_uint16(b: [byte], v: uint16) {
    byteorder::le_put_uint16(b, v)
}

export function le_put_uint64(b: [byte], v: uint64) {
    byteorder::le_put_uint64(b, v)
}

export function be_append_uint16(b: [byte], v: uint16) -> [byte] {
    return byteorder::be_append_uint16(b, v)
}

export function be_append_uint32(b: [byte], v: uint32) -> [byte] {
    return byteorder::be_append_uint32(b, v)
}

export function be_append_uint64(b: [byte], v: uint64) -> [byte] {
    return byteorder::be_append_uint64(b, v)
}
