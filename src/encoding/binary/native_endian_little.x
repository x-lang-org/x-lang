// Copyright 2023 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
//go:build 386 || amd64 || amd64p32 || alpha || arm || arm64 || loong64 || mipsle || mips64le || mips64p32le || nios2 || ppc64le || riscv || riscv64 || sh || wasm

// Translated from go1.27.5 src/encoding/binary/native_endian_little.go
module binary

struct NativeEndian {
    little_endian: LittleEndian,
}

export function (self_recv: NativeEndian).append_uint16(b: [byte], v: uint16) -> [byte] {
    return self_recv.little_endian.append_uint16(b, v)
}

export function (self_recv: NativeEndian).append_uint32(b: [byte], v: uint32) -> [byte] {
    return self_recv.little_endian.append_uint32(b, v)
}

export function (self_recv: NativeEndian).append_uint64(b: [byte], v: uint64) -> [byte] {
    return self_recv.little_endian.append_uint64(b, v)
}

export function (self_recv: NativeEndian).put_uint16(b: [byte], v: uint16) {
    self_recv.little_endian.put_uint16(b, v)
}

export function (self_recv: NativeEndian).put_uint32(b: [byte], v: uint32) {
    self_recv.little_endian.put_uint32(b, v)
}

export function (self_recv: NativeEndian).put_uint64(b: [byte], v: uint64) {
    self_recv.little_endian.put_uint64(b, v)
}

export function (self_recv: NativeEndian).uint16(b: [byte]) -> uint16 {
    return self_recv.little_endian.uint16(b)
}

export function (self_recv: NativeEndian).uint32(b: [byte]) -> uint32 {
    return self_recv.little_endian.uint32(b)
}

export function (self_recv: NativeEndian).uint64(b: [byte]) -> uint64 {
    return self_recv.little_endian.uint64(b)
}

// native_endian is the native-endian implementation of `ByteOrder` and `AppendByteOrder`.
export let mutable native_endian = NativeEndian {}
