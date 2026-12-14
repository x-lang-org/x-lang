// Copyright 2014 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/runtime/pprof/protobuf.go
module pprof

// A protobuf is a simple protocol buffer encoder.
struct Protobuf {
    data: [byte],
    tmp: [byte; 16],
    nest: integer,
}

function (mutable b: &Protobuf).varint(mutable x: uint64) {
    while x >= 128 {
        b.data = b.data.appending((x as byte) | 0x80)
        x >>= 7
    }
    b.data = b.data.appending(x as byte)
}

function (mutable b: &Protobuf).length(tag: integer, len: integer) {
    b.varint(((tag as uint64) << 3) | 2)
    b.varint(len as uint64)
}

function (mutable b: &Protobuf).uint64(tag: integer, x: uint64) {
    b.varint(((tag as uint64) << 3) | 0)
    b.varint(x)
}

function (mutable b: &Protobuf).uint64s(tag: integer, x: [uint64]) {
    if x.length() > 2 {
        let n1 = b.data.length()
        for u in x {
            b.varint(u)
        }
        let n2 = b.data.length()
        b.length(tag, n2 - n1)
        let n3 = b.data.length()
        b.tmp[..].copy_from(b.data[n2..<n3])
        b.data[n1 + n3 - n2..].copy_from(b.data[n1..<n2])
        b.data[n1..].copy_from(b.tmp[..<n3 - n2])
        return
    }
    for u in x {
        b.uint64(tag, u)
    }
}

function (mutable b: &Protobuf).uint64_opt(tag: integer, x: uint64) {
    if x == 0 {
        return
    }
    b.uint64(tag, x)
}

function (mutable b: &Protobuf).int64(tag: integer, x: int64) {
    let u = x as uint64
    b.uint64(tag, u)
}

function (mutable b: &Protobuf).int64_opt(tag: integer, x: int64) {
    if x == 0 {
        return
    }
    b.int64(tag, x)
}

function (mutable b: &Protobuf).int64s(tag: integer, x: [int64]) {
    if x.length() > 2 {
        let n1 = b.data.length()
        for u in x {
            b.varint(u as uint64)
        }
        let n2 = b.data.length()
        b.length(tag, n2 - n1)
        let n3 = b.data.length()
        b.tmp[..].copy_from(b.data[n2..<n3])
        b.data[n1 + n3 - n2..].copy_from(b.data[n1..<n2])
        b.data[n1..].copy_from(b.tmp[..<n3 - n2])
        return
    }
    for u in x {
        b.int64(tag, u)
    }
}

function (mutable b: &Protobuf).string(tag: integer, x: string) {
    b.length(tag, x.length())
    b.data = b.data.extend(x)
}

function (mutable b: &Protobuf).strings(tag: integer, x: [string]) {
    for s in x {
        b.string(tag, s)
    }
}

function (mutable b: &Protobuf).string_opt(tag: integer, x: string) {
    if x == "" {
        return
    }
    b.string(tag, x)
}

function (mutable b: &Protobuf).bool(tag: integer, x: boolean) {
    if x {
        b.uint64(tag, 1)
    } else {
        b.uint64(tag, 0)
    }
}

function (mutable b: &Protobuf).bool_opt(tag: integer, x: boolean) {
    if not x {
        return
    }
    b.bool(tag, x)
}

type MsgOffset = integer

function (mutable b: &Protobuf).start_message() -> MsgOffset {
    b.nest += 1
    return b.data.length() as MsgOffset
}

function (mutable b: &Protobuf).end_message(tag: integer, start: MsgOffset) {
    let n1 = start as integer
    let n2 = b.data.length()
    b.length(tag, n2 - n1)
    let n3 = b.data.length()
    b.tmp[..].copy_from(b.data[n2..<n3])
    b.data[n1 + n3 - n2..].copy_from(b.data[n1..<n2])
    b.data[n1..].copy_from(b.tmp[..<n3 - n2])
    b.nest -= 1
}
