// Copyright 2016 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
//go:build solaris

// Translated from go1.27.5 src/vendor/golang.org/x/net/lif/binary.go
module lif

import unsafe as _

//go:linkname little_endian golang.org/x/net/lif.littleEndian
let mutable little_endian: BinaryLittleEndian

//go:linkname big_endian golang.org/x/net/lif.bigEndian
let mutable big_endian: BinaryBigEndian

interface BinaryByteOrder {
    function uint16(_: [byte]) -> uint16
    function uint32(_: [byte]) -> uint32
    function uint64(_: [byte]) -> uint64
    function put_uint16(_: [byte], _: uint16)
    function put_uint32(_: [byte], _: uint32)
    function put_uint64(_: [byte], _: uint64)
}

struct BinaryLittleEndian {}

export function (BinaryLittleEndian).uint16(b: [byte]) -> uint16 {
    _ = b[1]
    return (b[0] as uint16) | ((b[1] as uint16) << 8)
}

export function (BinaryLittleEndian).put_uint16(mutable b: [byte], v: uint16) {
    _ = b[1]
    b[0] = v as byte
    b[1] = (v >> 8) as byte
}

export function (BinaryLittleEndian).uint32(b: [byte]) -> uint32 {
    _ = b[3]
    return (b[0] as uint32) | ((b[1] as uint32) << 8) | ((b[2] as uint32) << 16) | ((b[3] as uint32) << 24)
}

export function (BinaryLittleEndian).put_uint32(mutable b: [byte], v: uint32) {
    _ = b[3]
    b[0] = v as byte
    b[1] = (v >> 8) as byte
    b[2] = (v >> 16) as byte
    b[3] = (v >> 24) as byte
}

export function (BinaryLittleEndian).uint64(b: [byte]) -> uint64 {
    _ = b[7]
    return (b[0] as uint64) | ((b[1] as uint64) << 8) | ((b[2] as uint64) << 16) | ((b[3] as uint64) << 24) | ((b[4] as uint64) << 32) | ((b[5] as uint64) << 40) | ((b[6] as uint64) << 48) | ((b[7] as uint64) << 56)
}

export function (BinaryLittleEndian).put_uint64(mutable b: [byte], v: uint64) {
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

struct BinaryBigEndian {}

export function (BinaryBigEndian).uint16(b: [byte]) -> uint16 {
    _ = b[1]
    return (b[1] as uint16) | ((b[0] as uint16) << 8)
}

export function (BinaryBigEndian).put_uint16(mutable b: [byte], v: uint16) {
    _ = b[1]
    b[0] = (v >> 8) as byte
    b[1] = v as byte
}

export function (BinaryBigEndian).uint32(b: [byte]) -> uint32 {
    _ = b[3]
    return (b[3] as uint32) | ((b[2] as uint32) << 8) | ((b[1] as uint32) << 16) | ((b[0] as uint32) << 24)
}

export function (BinaryBigEndian).put_uint32(mutable b: [byte], v: uint32) {
    _ = b[3]
    b[0] = (v >> 24) as byte
    b[1] = (v >> 16) as byte
    b[2] = (v >> 8) as byte
    b[3] = v as byte
}

export function (BinaryBigEndian).uint64(b: [byte]) -> uint64 {
    _ = b[7]
    return (b[7] as uint64) | ((b[6] as uint64) << 8) | ((b[5] as uint64) << 16) | ((b[4] as uint64) << 24) | ((b[3] as uint64) << 32) | ((b[2] as uint64) << 40) | ((b[1] as uint64) << 48) | ((b[0] as uint64) << 56)
}

export function (BinaryBigEndian).put_uint64(mutable b: [byte], v: uint64) {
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
