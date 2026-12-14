// Copyright 2016 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
//go:build darwin || dragonfly || freebsd || netbsd || openbsd

// Translated from go1.27.5 src/internal/routebsd/binary.go
module routebsd

import internal.byteorder

let mutable little_endian = BinaryLittleEndian {}

let mutable big_endian = BinaryBigEndian {}

interface BinaryByteOrder {
    function uint16(_: [byte]) -> uint16
    function uint32(_: [byte]) -> uint32
    function uint64(_: [byte]) -> uint64
}

struct BinaryLittleEndian {}

export function (BinaryLittleEndian).uint16(b: [byte]) -> uint16 {
    return byteorder::le_uint16(b)
}

export function (BinaryLittleEndian).uint32(b: [byte]) -> uint32 {
    return byteorder::le_uint32(b)
}

export function (BinaryLittleEndian).uint64(b: [byte]) -> uint64 {
    return byteorder::le_uint64(b)
}

struct BinaryBigEndian {}

export function (BinaryBigEndian).uint16(b: [byte]) -> uint16 {
    return byteorder::be_uint16(b)
}

export function (BinaryBigEndian).uint32(b: [byte]) -> uint32 {
    return byteorder::be_uint32(b)
}

export function (BinaryBigEndian).uint64(b: [byte]) -> uint64 {
    return byteorder::be_uint64(b)
}
