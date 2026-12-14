// Copyright 2011 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// Package fnv implements FNV-1 and FNV-1a, non-cryptographic hash functions
// created by Glenn Fowler, Landon Curt Noll, and Phong Vo.
// See
// https://en.wikipedia.org/wiki/Fowler-Noll-Vo_hash_function.
//
// All the hash.Hash implementations returned by this package also
// implement encoding.BinaryMarshaler and encoding.BinaryUnmarshaler to
// marshal and unmarshal the internal state of the hash.

// Translated from go1.27.5 src/hash/fnv/fnv.go
module fnv

import errors
import hash
import internal.byteorder
import math.bits

type Sum32 = uint32

type Sum32a = uint32

type Sum64 = uint64

type Sum64a = uint64

type Sum128 = [uint64; 2]

type Sum128a = [uint64; 2]

const OFFSET32 = 2166136261

const OFFSET64 = 14695981039346656037

const OFFSET128_LOWER = 0x62b821756295c58d

const OFFSET128_HIGHER = 0x6c62272e07bb0142

const PRIME32 = 16777619

const PRIME64 = 1099511628211

const PRIME128_LOWER = 0x13b

const PRIME128_SHIFT = 24

// new32 returns a new 32-bit FNV-1 `hash::Hash`.
// Its Sum method will lay the value out in big-endian byte order.
export function new32() -> hash::Hash32 {
    let mutable s: Sum32 = OFFSET32
    return &s
}

// new32a returns a new 32-bit FNV-1a `hash::Hash`.
// Its Sum method will lay the value out in big-endian byte order.
export function new32a() -> hash::Hash32 {
    let mutable s: Sum32a = OFFSET32
    return &s
}

// new64 returns a new 64-bit FNV-1 `hash::Hash`.
// Its Sum method will lay the value out in big-endian byte order.
export function new64() -> hash::Hash64 {
    let mutable s: Sum64 = OFFSET64
    return &s
}

// new64a returns a new 64-bit FNV-1a `hash::Hash`.
// Its Sum method will lay the value out in big-endian byte order.
export function new64a() -> hash::Hash64 {
    let mutable s: Sum64a = OFFSET64
    return &s
}

// new128 returns a new 128-bit FNV-1 `hash::Hash`.
// Its Sum method will lay the value out in big-endian byte order.
export function new128() -> hash::Hash {
    let mutable s: Sum128 = Sum128::zero()
    s[0] = OFFSET128_HIGHER
    s[1] = OFFSET128_LOWER
    return &s
}

// new128a returns a new 128-bit FNV-1a `hash::Hash`.
// Its Sum method will lay the value out in big-endian byte order.
export function new128a() -> hash::Hash {
    let mutable s: Sum128a = Sum128a::zero()
    s[0] = OFFSET128_HIGHER
    s[1] = OFFSET128_LOWER
    return &s
}

export function (mutable s: &Sum32).reset() {
    *s = OFFSET32
}

export function (mutable s: &Sum32a).reset() {
    *s = OFFSET32
}

export function (mutable s: &Sum64).reset() {
    *s = OFFSET64
}

export function (mutable s: &Sum64a).reset() {
    *s = OFFSET64
}

export function (mutable s: &Sum128).reset() {
    s[0] = OFFSET128_HIGHER
    s[1] = OFFSET128_LOWER
}

export function (mutable s: &Sum128a).reset() {
    s[0] = OFFSET128_HIGHER
    s[1] = OFFSET128_LOWER
}

export function (s: &Sum32).sum32() -> uint32 {
    return (*s) as uint32
}

export function (s: &Sum32a).sum32() -> uint32 {
    return (*s) as uint32
}

export function (s: &Sum64).sum64() -> uint64 {
    return (*s) as uint64
}

export function (s: &Sum64a).sum64() -> uint64 {
    return (*s) as uint64
}

export function (mutable s: &Sum32).write(data: [byte]) -> (integer, Error) {
    let mutable hash = *s
    for c in data {
        hash *= PRIME32
        hash ^= c as Sum32
    }
    *s = hash
    return (data.length(), nil)
}

export function (mutable s: &Sum32a).write(data: [byte]) -> (integer, Error) {
    let mutable hash = *s
    for c in data {
        hash ^= c as Sum32a
        hash *= PRIME32
    }
    *s = hash
    return (data.length(), nil)
}

export function (mutable s: &Sum64).write(data: [byte]) -> (integer, Error) {
    let mutable hash = *s
    for c in data {
        hash *= PRIME64
        hash ^= c as Sum64
    }
    *s = hash
    return (data.length(), nil)
}

export function (mutable s: &Sum64a).write(data: [byte]) -> (integer, Error) {
    let mutable hash = *s
    for c in data {
        hash ^= c as Sum64a
        hash *= PRIME64
    }
    *s = hash
    return (data.length(), nil)
}

export function (mutable s: &Sum128).write(data: [byte]) -> (integer, Error) {
    for c in data {
        let (mutable s0, s1) = bits::mul64(PRIME128_LOWER, s[1])
        s0 += (s[1] << PRIME128_SHIFT) + PRIME128_LOWER * s[0]
        s[1] = s1
        s[0] = s0
        s[1] ^= c as uint64
    }
    return (data.length(), nil)
}

export function (mutable s: &Sum128a).write(data: [byte]) -> (integer, Error) {
    for c in data {
        s[1] ^= c as uint64
        let (mutable s0, s1) = bits::mul64(PRIME128_LOWER, s[1])
        s0 += (s[1] << PRIME128_SHIFT) + PRIME128_LOWER * s[0]
        s[1] = s1
        s[0] = s0
    }
    return (data.length(), nil)
}

export function (s: &Sum32).size() -> integer {
    return 4
}

export function (s: &Sum32a).size() -> integer {
    return 4
}

export function (s: &Sum64).size() -> integer {
    return 8
}

export function (s: &Sum64a).size() -> integer {
    return 8
}

export function (s: &Sum128).size() -> integer {
    return 16
}

export function (s: &Sum128a).size() -> integer {
    return 16
}

export function (s: &Sum32).block_size() -> integer {
    return 1
}

export function (s: &Sum32a).block_size() -> integer {
    return 1
}

export function (s: &Sum64).block_size() -> integer {
    return 1
}

export function (s: &Sum64a).block_size() -> integer {
    return 1
}

export function (s: &Sum128).block_size() -> integer {
    return 1
}

export function (s: &Sum128a).block_size() -> integer {
    return 1
}

export function (s: &Sum32).sum(in: [byte]) -> [byte] {
    let v = (*s) as uint32
    return byteorder::be_append_uint32(in, v)
}

export function (s: &Sum32a).sum(in: [byte]) -> [byte] {
    let v = (*s) as uint32
    return byteorder::be_append_uint32(in, v)
}

export function (s: &Sum64).sum(in: [byte]) -> [byte] {
    let v = (*s) as uint64
    return byteorder::be_append_uint64(in, v)
}

export function (s: &Sum64a).sum(in: [byte]) -> [byte] {
    let v = (*s) as uint64
    return byteorder::be_append_uint64(in, v)
}

export function (s: &Sum128).sum(in: [byte]) -> [byte] {
    let ret = byteorder::be_append_uint64(in, s[0])
    return byteorder::be_append_uint64(ret, s[1])
}

export function (s: &Sum128a).sum(in: [byte]) -> [byte] {
    let ret = byteorder::be_append_uint64(in, s[0])
    return byteorder::be_append_uint64(ret, s[1])
}

const MAGIC32 = "fnv\x01"

const MAGIC32A = "fnv\x02"

const MAGIC64 = "fnv\x03"

const MAGIC64A = "fnv\x04"

const MAGIC128 = "fnv\x05"

const MAGIC128A = "fnv\x06"

const MARSHALED_SIZE32 = MAGIC32.length() + 4

const MARSHALED_SIZE64 = MAGIC64.length() + 8

const MARSHALED_SIZE128 = MAGIC128.length() + 8 * 2

export function (s: &Sum32).append_binary(mutable b: [byte]) -> ([byte], Error) {
    b = b.extend(MAGIC32)
    b = byteorder::be_append_uint32(b, (*s) as uint32)
    return (b, nil)
}

export function (mutable s: &Sum32).marshal_binary() -> ([byte], Error) {
    return s.append_binary(([byte])::with_capacity(MARSHALED_SIZE32))
}

export function (s: &Sum32a).append_binary(mutable b: [byte]) -> ([byte], Error) {
    b = b.extend(MAGIC32A)
    b = byteorder::be_append_uint32(b, (*s) as uint32)
    return (b, nil)
}

export function (mutable s: &Sum32a).marshal_binary() -> ([byte], Error) {
    return s.append_binary(([byte])::with_capacity(MARSHALED_SIZE32))
}

export function (s: &Sum64).append_binary(mutable b: [byte]) -> ([byte], Error) {
    b = b.extend(MAGIC64)
    b = byteorder::be_append_uint64(b, (*s) as uint64)
    return (b, nil)
}

export function (mutable s: &Sum64).marshal_binary() -> ([byte], Error) {
    return s.append_binary(([byte])::with_capacity(MARSHALED_SIZE64))
}

export function (s: &Sum64a).append_binary(mutable b: [byte]) -> ([byte], Error) {
    b = b.extend(MAGIC64A)
    b = byteorder::be_append_uint64(b, (*s) as uint64)
    return (b, nil)
}

export function (mutable s: &Sum64a).marshal_binary() -> ([byte], Error) {
    return s.append_binary(([byte])::with_capacity(MARSHALED_SIZE64))
}

export function (s: &Sum128).append_binary(mutable b: [byte]) -> ([byte], Error) {
    b = b.extend(MAGIC128)
    b = byteorder::be_append_uint64(b, s[0])
    b = byteorder::be_append_uint64(b, s[1])
    return (b, nil)
}

export function (mutable s: &Sum128).marshal_binary() -> ([byte], Error) {
    return s.append_binary(([byte])::with_capacity(MARSHALED_SIZE128))
}

export function (s: &Sum128a).append_binary(mutable b: [byte]) -> ([byte], Error) {
    b = b.extend(MAGIC128A)
    b = byteorder::be_append_uint64(b, s[0])
    b = byteorder::be_append_uint64(b, s[1])
    return (b, nil)
}

export function (mutable s: &Sum128a).marshal_binary() -> ([byte], Error) {
    return s.append_binary(([byte])::with_capacity(MARSHALED_SIZE128))
}

export function (mutable s: &Sum32).unmarshal_binary(b: [byte]) -> Error {
    if b.length() < MAGIC32.length() or b[..<MAGIC32.length()] as string != MAGIC32 {
        return errors::new("hash/fnv: invalid hash state identifier")
    }
    if b.length() != MARSHALED_SIZE32 {
        return errors::new("hash/fnv: invalid hash state size")
    }
    *s = byteorder::be_uint32(b[4..]) as Sum32
    return nil
}

export function (mutable s: &Sum32a).unmarshal_binary(b: [byte]) -> Error {
    if b.length() < MAGIC32A.length() or b[..<MAGIC32A.length()] as string != MAGIC32A {
        return errors::new("hash/fnv: invalid hash state identifier")
    }
    if b.length() != MARSHALED_SIZE32 {
        return errors::new("hash/fnv: invalid hash state size")
    }
    *s = byteorder::be_uint32(b[4..]) as Sum32a
    return nil
}

export function (mutable s: &Sum64).unmarshal_binary(b: [byte]) -> Error {
    if b.length() < MAGIC64.length() or b[..<MAGIC64.length()] as string != MAGIC64 {
        return errors::new("hash/fnv: invalid hash state identifier")
    }
    if b.length() != MARSHALED_SIZE64 {
        return errors::new("hash/fnv: invalid hash state size")
    }
    *s = byteorder::be_uint64(b[4..]) as Sum64
    return nil
}

export function (mutable s: &Sum64a).unmarshal_binary(b: [byte]) -> Error {
    if b.length() < MAGIC64A.length() or b[..<MAGIC64A.length()] as string != MAGIC64A {
        return errors::new("hash/fnv: invalid hash state identifier")
    }
    if b.length() != MARSHALED_SIZE64 {
        return errors::new("hash/fnv: invalid hash state size")
    }
    *s = byteorder::be_uint64(b[4..]) as Sum64a
    return nil
}

export function (mutable s: &Sum128).unmarshal_binary(b: [byte]) -> Error {
    if b.length() < MAGIC128.length() or b[..<MAGIC128.length()] as string != MAGIC128 {
        return errors::new("hash/fnv: invalid hash state identifier")
    }
    if b.length() != MARSHALED_SIZE128 {
        return errors::new("hash/fnv: invalid hash state size")
    }
    s[0] = byteorder::be_uint64(b[4..])
    s[1] = byteorder::be_uint64(b[12..])
    return nil
}

export function (mutable s: &Sum128a).unmarshal_binary(b: [byte]) -> Error {
    if b.length() < MAGIC128A.length() or b[..<MAGIC128A.length()] as string != MAGIC128A {
        return errors::new("hash/fnv: invalid hash state identifier")
    }
    if b.length() != MARSHALED_SIZE128 {
        return errors::new("hash/fnv: invalid hash state size")
    }
    s[0] = byteorder::be_uint64(b[4..])
    s[1] = byteorder::be_uint64(b[12..])
    return nil
}

export function (d: &Sum32).clone() -> (hash::Cloner, Error) {
    let mutable r = *d
    return (&r, nil)
}

export function (d: &Sum32a).clone() -> (hash::Cloner, Error) {
    let mutable r = *d
    return (&r, nil)
}

export function (d: &Sum64).clone() -> (hash::Cloner, Error) {
    let mutable r = *d
    return (&r, nil)
}

export function (d: &Sum64a).clone() -> (hash::Cloner, Error) {
    let mutable r = *d
    return (&r, nil)
}

export function (d: &Sum128).clone() -> (hash::Cloner, Error) {
    let mutable r = *d
    return (&r, nil)
}

export function (d: &Sum128a).clone() -> (hash::Cloner, Error) {
    let mutable r = *d
    return (&r, nil)
}
