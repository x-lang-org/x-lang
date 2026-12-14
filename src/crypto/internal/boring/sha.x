// Copyright 2017 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
//go:build boringcrypto && linux && (amd64 || arm64) && !android && !msan

// Translated from go1.27.5 src/crypto/internal/boring/sha.go
module boring

import "C" as c
import errors
import hash
import internal.byteorder
import unsafe

export function sha1(p: [byte]) -> [byte; 20] {
    let sum: [byte; 20] = ([byte; 20])::zero()
    if c::goboringcrypto_gosha1((&(*addr(p))) as unsafe::Pointer, c::size_t(p.length()), (&(*addr(sum[..]))) as unsafe::Pointer) == 0 {
        panic("boringcrypto: SHA1 failed")
    }
    return sum
}

export function sha224(p: [byte]) -> [byte; 28] {
    let sum: [byte; 28] = ([byte; 28])::zero()
    if c::goboringcrypto_gosha224((&(*addr(p))) as unsafe::Pointer, c::size_t(p.length()), (&(*addr(sum[..]))) as unsafe::Pointer) == 0 {
        panic("boringcrypto: SHA224 failed")
    }
    return sum
}

export function sha256(p: [byte]) -> [byte; 32] {
    let sum: [byte; 32] = ([byte; 32])::zero()
    if c::goboringcrypto_gosha256((&(*addr(p))) as unsafe::Pointer, c::size_t(p.length()), (&(*addr(sum[..]))) as unsafe::Pointer) == 0 {
        panic("boringcrypto: SHA256 failed")
    }
    return sum
}

export function sha384(p: [byte]) -> [byte; 48] {
    let sum: [byte; 48] = ([byte; 48])::zero()
    if c::goboringcrypto_gosha384((&(*addr(p))) as unsafe::Pointer, c::size_t(p.length()), (&(*addr(sum[..]))) as unsafe::Pointer) == 0 {
        panic("boringcrypto: SHA384 failed")
    }
    return sum
}

export function sha512(p: [byte]) -> [byte; 64] {
    let sum: [byte; 64] = ([byte; 64])::zero()
    if c::goboringcrypto_gosha512((&(*addr(p))) as unsafe::Pointer, c::size_t(p.length()), (&(*addr(sum[..]))) as unsafe::Pointer) == 0 {
        panic("boringcrypto: SHA512 failed")
    }
    return sum
}

// new_sha1 returns a new SHA1 hash.
export function new_sha1() -> hash::Hash {
    let mutable h = &Sha1Hash {}
    h.reset()
    return h
}

struct Sha1Hash {
    ctx: c::GO_SHA_CTX,
    out: [byte; 20],
}

struct Sha1Ctx {
    h: [uint32; 5],
    nl: uint32,
    nh: uint32,
    x: [byte; 64],
    nx: uint32,
}

function (mutable h: &Sha1Hash).noescape_ctx() -> &c::GO_SHA_CTX {
    return (*c::go_sha_ctx)(noescape((&h.ctx) as unsafe::Pointer))
}

export function (mutable h: &Sha1Hash).reset() {
    c::goboringcrypto_sha1_init(h.noescape_ctx())
}

export function (h: &Sha1Hash).size() -> integer {
    return 20
}

export function (h: &Sha1Hash).block_size() -> integer {
    return 64
}

export function (mutable h: &Sha1Hash).sum(dst: [byte]) -> [byte] {
    return h.sum_inner(dst)
}

export function (mutable h: &Sha1Hash).write(p: [byte]) -> (integer, Error) {
    if p.length() > 0 and c::goboringcrypto_sha1_update(h.noescape_ctx(), (&(*addr(p))) as unsafe::Pointer, c::size_t(p.length())) == 0 {
        panic("boringcrypto: SHA1_Update failed")
    }
    return (p.length(), nil)
}

function (h0: &Sha1Hash).sum_inner(dst: [byte]) -> [byte] {
    let mutable h = *h0
    if c::goboringcrypto_sha1_final((*c::uint8_t)(noescape((&h.out[0]) as unsafe::Pointer)), h.noescape_ctx()) == 0 {
        panic("boringcrypto: SHA1_Final failed")
    }
    return dst.extend(h.out[..])
}

const SHA1_MAGIC = "sha\x01"

const SHA1_MARSHALED_SIZE = SHA1_MAGIC.length() + 5 * 4 + 64 + 8

export function (mutable h: &Sha1Hash).marshal_binary() -> ([byte], Error) {
    return h.append_binary(([byte])::with_capacity(SHA1_MARSHALED_SIZE))
}

export function (mutable h: &Sha1Hash).append_binary(mutable b: [byte]) -> ([byte], Error) {
    let d = (&h.ctx) as unsafe::Pointer as &Sha1Ctx
    b = b.extend(SHA1_MAGIC)
    b = byteorder::be_append_uint32(b, d.h[0])
    b = byteorder::be_append_uint32(b, d.h[1])
    b = byteorder::be_append_uint32(b, d.h[2])
    b = byteorder::be_append_uint32(b, d.h[3])
    b = byteorder::be_append_uint32(b, d.h[4])
    b = b.extend(d.x[..<d.nx])
    b = b.extend(([byte])::with_length(d.x.length() - (d.nx as integer)))
    b = byteorder::be_append_uint64(b, ((d.nl as uint64) >> 3) | ((d.nh as uint64) << 29))
    return (b, nil)
}

export function (mutable h: &Sha1Hash).unmarshal_binary(mutable b: [byte]) -> Error {
    if b.length() < SHA1_MAGIC.length() or b[..<SHA1_MAGIC.length()] as string != SHA1_MAGIC {
        return errors::new("crypto/sha1: invalid hash state identifier")
    }
    if b.length() != SHA1_MARSHALED_SIZE {
        return errors::new("crypto/sha1: invalid hash state size")
    }
    let mutable d = (&h.ctx) as unsafe::Pointer as &Sha1Ctx
    b = b[SHA1_MAGIC.length()..]
    (b, d.h[0]) = consume_uint32(b)
    (b, d.h[1]) = consume_uint32(b)
    (b, d.h[2]) = consume_uint32(b)
    (b, d.h[3]) = consume_uint32(b)
    (b, d.h[4]) = consume_uint32(b)
    b = b[d.x[..].copy_from(b)..]
    let mutable n: uint64 = 0
    (b, n) = consume_uint64(b)
    d.nl = (n << 3) as uint32
    d.nh = (n >> 29) as uint32
    d.nx = (n as uint32) % 64
    return nil
}

// new_sha224 returns a new SHA224 hash.
export function new_sha224() -> hash::Hash {
    let mutable h = &Sha224Hash {}
    h.reset()
    return h
}

struct Sha224Hash {
    ctx: c::GO_SHA256_CTX,
    out: [byte; 224 / 8],
}

function (mutable h: &Sha224Hash).noescape_ctx() -> &c::GO_SHA256_CTX {
    return (*c::go_sha256_ctx)(noescape((&h.ctx) as unsafe::Pointer))
}

export function (mutable h: &Sha224Hash).reset() {
    c::goboringcrypto_sha224_init(h.noescape_ctx())
}

export function (h: &Sha224Hash).size() -> integer {
    return 224 / 8
}

export function (h: &Sha224Hash).block_size() -> integer {
    return 64
}

export function (mutable h: &Sha224Hash).sum(dst: [byte]) -> [byte] {
    return h.sum_inner(dst)
}

export function (mutable h: &Sha224Hash).write(p: [byte]) -> (integer, Error) {
    if p.length() > 0 and c::goboringcrypto_sha224_update(h.noescape_ctx(), (&(*addr(p))) as unsafe::Pointer, c::size_t(p.length())) == 0 {
        panic("boringcrypto: SHA224_Update failed")
    }
    return (p.length(), nil)
}

function (h0: &Sha224Hash).sum_inner(dst: [byte]) -> [byte] {
    let mutable h = *h0
    if c::goboringcrypto_sha224_final((*c::uint8_t)(noescape((&h.out[0]) as unsafe::Pointer)), h.noescape_ctx()) == 0 {
        panic("boringcrypto: SHA224_Final failed")
    }
    return dst.extend(h.out[..])
}

// new_sha256 returns a new SHA256 hash.
export function new_sha256() -> hash::Hash {
    let mutable h = &Sha256Hash {}
    h.reset()
    return h
}

struct Sha256Hash {
    ctx: c::GO_SHA256_CTX,
    out: [byte; 256 / 8],
}

function (mutable h: &Sha256Hash).noescape_ctx() -> &c::GO_SHA256_CTX {
    return (*c::go_sha256_ctx)(noescape((&h.ctx) as unsafe::Pointer))
}

export function (mutable h: &Sha256Hash).reset() {
    c::goboringcrypto_sha256_init(h.noescape_ctx())
}

export function (h: &Sha256Hash).size() -> integer {
    return 256 / 8
}

export function (h: &Sha256Hash).block_size() -> integer {
    return 64
}

export function (mutable h: &Sha256Hash).sum(dst: [byte]) -> [byte] {
    return h.sum_inner(dst)
}

export function (mutable h: &Sha256Hash).write(p: [byte]) -> (integer, Error) {
    if p.length() > 0 and c::goboringcrypto_sha256_update(h.noescape_ctx(), (&(*addr(p))) as unsafe::Pointer, c::size_t(p.length())) == 0 {
        panic("boringcrypto: SHA256_Update failed")
    }
    return (p.length(), nil)
}

function (h0: &Sha256Hash).sum_inner(dst: [byte]) -> [byte] {
    let mutable h = *h0
    if c::goboringcrypto_sha256_final((*c::uint8_t)(noescape((&h.out[0]) as unsafe::Pointer)), h.noescape_ctx()) == 0 {
        panic("boringcrypto: SHA256_Final failed")
    }
    return dst.extend(h.out[..])
}

const MAGIC224 = "sha\x02"

const MAGIC256 = "sha\x03"

const MARSHALED_SIZE256 = MAGIC256.length() + 8 * 4 + 64 + 8

struct Sha256Ctx {
    h: [uint32; 8],
    nl: uint32,
    nh: uint32,
    x: [byte; 64],
    nx: uint32,
}

export function (mutable h: &Sha224Hash).marshal_binary() -> ([byte], Error) {
    return h.append_binary(([byte])::with_capacity(MARSHALED_SIZE256))
}

export function (mutable h: &Sha224Hash).append_binary(mutable b: [byte]) -> ([byte], Error) {
    let d = (&h.ctx) as unsafe::Pointer as &Sha256Ctx
    b = b.extend(MAGIC224)
    b = byteorder::be_append_uint32(b, d.h[0])
    b = byteorder::be_append_uint32(b, d.h[1])
    b = byteorder::be_append_uint32(b, d.h[2])
    b = byteorder::be_append_uint32(b, d.h[3])
    b = byteorder::be_append_uint32(b, d.h[4])
    b = byteorder::be_append_uint32(b, d.h[5])
    b = byteorder::be_append_uint32(b, d.h[6])
    b = byteorder::be_append_uint32(b, d.h[7])
    b = b.extend(d.x[..<d.nx])
    b = b.extend(([byte])::with_length(d.x.length() - (d.nx as integer)))
    b = byteorder::be_append_uint64(b, ((d.nl as uint64) >> 3) | ((d.nh as uint64) << 29))
    return (b, nil)
}

export function (mutable h: &Sha256Hash).marshal_binary() -> ([byte], Error) {
    return h.append_binary(([byte])::with_capacity(MARSHALED_SIZE256))
}

export function (mutable h: &Sha256Hash).append_binary(mutable b: [byte]) -> ([byte], Error) {
    let d = (&h.ctx) as unsafe::Pointer as &Sha256Ctx
    b = b.extend(MAGIC256)
    b = byteorder::be_append_uint32(b, d.h[0])
    b = byteorder::be_append_uint32(b, d.h[1])
    b = byteorder::be_append_uint32(b, d.h[2])
    b = byteorder::be_append_uint32(b, d.h[3])
    b = byteorder::be_append_uint32(b, d.h[4])
    b = byteorder::be_append_uint32(b, d.h[5])
    b = byteorder::be_append_uint32(b, d.h[6])
    b = byteorder::be_append_uint32(b, d.h[7])
    b = b.extend(d.x[..<d.nx])
    b = b.extend(([byte])::with_length(d.x.length() - (d.nx as integer)))
    b = byteorder::be_append_uint64(b, ((d.nl as uint64) >> 3) | ((d.nh as uint64) << 29))
    return (b, nil)
}

export function (mutable h: &Sha224Hash).unmarshal_binary(mutable b: [byte]) -> Error {
    if b.length() < MAGIC224.length() or b[..<MAGIC224.length()] as string != MAGIC224 {
        return errors::new("crypto/sha256: invalid hash state identifier")
    }
    if b.length() != MARSHALED_SIZE256 {
        return errors::new("crypto/sha256: invalid hash state size")
    }
    let mutable d = (&h.ctx) as unsafe::Pointer as &Sha256Ctx
    b = b[MAGIC224.length()..]
    (b, d.h[0]) = consume_uint32(b)
    (b, d.h[1]) = consume_uint32(b)
    (b, d.h[2]) = consume_uint32(b)
    (b, d.h[3]) = consume_uint32(b)
    (b, d.h[4]) = consume_uint32(b)
    (b, d.h[5]) = consume_uint32(b)
    (b, d.h[6]) = consume_uint32(b)
    (b, d.h[7]) = consume_uint32(b)
    b = b[d.x[..].copy_from(b)..]
    let mutable n: uint64 = 0
    (b, n) = consume_uint64(b)
    d.nl = (n << 3) as uint32
    d.nh = (n >> 29) as uint32
    d.nx = (n as uint32) % 64
    return nil
}

export function (mutable h: &Sha256Hash).unmarshal_binary(mutable b: [byte]) -> Error {
    if b.length() < MAGIC256.length() or b[..<MAGIC256.length()] as string != MAGIC256 {
        return errors::new("crypto/sha256: invalid hash state identifier")
    }
    if b.length() != MARSHALED_SIZE256 {
        return errors::new("crypto/sha256: invalid hash state size")
    }
    let mutable d = (&h.ctx) as unsafe::Pointer as &Sha256Ctx
    b = b[MAGIC256.length()..]
    (b, d.h[0]) = consume_uint32(b)
    (b, d.h[1]) = consume_uint32(b)
    (b, d.h[2]) = consume_uint32(b)
    (b, d.h[3]) = consume_uint32(b)
    (b, d.h[4]) = consume_uint32(b)
    (b, d.h[5]) = consume_uint32(b)
    (b, d.h[6]) = consume_uint32(b)
    (b, d.h[7]) = consume_uint32(b)
    b = b[d.x[..].copy_from(b)..]
    let mutable n: uint64 = 0
    (b, n) = consume_uint64(b)
    d.nl = (n << 3) as uint32
    d.nh = (n >> 29) as uint32
    d.nx = (n as uint32) % 64
    return nil
}

// new_sha384 returns a new SHA384 hash.
export function new_sha384() -> hash::Hash {
    let mutable h = &Sha384Hash {}
    h.reset()
    return h
}

struct Sha384Hash {
    ctx: c::GO_SHA512_CTX,
    out: [byte; 384 / 8],
}

function (mutable h: &Sha384Hash).noescape_ctx() -> &c::GO_SHA512_CTX {
    return (*c::go_sha512_ctx)(noescape((&h.ctx) as unsafe::Pointer))
}

export function (mutable h: &Sha384Hash).reset() {
    c::goboringcrypto_sha384_init(h.noescape_ctx())
}

export function (h: &Sha384Hash).size() -> integer {
    return 384 / 8
}

export function (h: &Sha384Hash).block_size() -> integer {
    return 128
}

export function (mutable h: &Sha384Hash).sum(dst: [byte]) -> [byte] {
    return h.sum_inner(dst)
}

export function (mutable h: &Sha384Hash).write(p: [byte]) -> (integer, Error) {
    if p.length() > 0 and c::goboringcrypto_sha384_update(h.noescape_ctx(), (&(*addr(p))) as unsafe::Pointer, c::size_t(p.length())) == 0 {
        panic("boringcrypto: SHA384_Update failed")
    }
    return (p.length(), nil)
}

function (h0: &Sha384Hash).sum_inner(dst: [byte]) -> [byte] {
    let mutable h = *h0
    if c::goboringcrypto_sha384_final((*c::uint8_t)(noescape((&h.out[0]) as unsafe::Pointer)), h.noescape_ctx()) == 0 {
        panic("boringcrypto: SHA384_Final failed")
    }
    return dst.extend(h.out[..])
}

// new_sha512 returns a new SHA512 hash.
export function new_sha512() -> hash::Hash {
    let mutable h = &Sha512Hash {}
    h.reset()
    return h
}

struct Sha512Hash {
    ctx: c::GO_SHA512_CTX,
    out: [byte; 512 / 8],
}

function (mutable h: &Sha512Hash).noescape_ctx() -> &c::GO_SHA512_CTX {
    return (*c::go_sha512_ctx)(noescape((&h.ctx) as unsafe::Pointer))
}

export function (mutable h: &Sha512Hash).reset() {
    c::goboringcrypto_sha512_init(h.noescape_ctx())
}

export function (h: &Sha512Hash).size() -> integer {
    return 512 / 8
}

export function (h: &Sha512Hash).block_size() -> integer {
    return 128
}

export function (mutable h: &Sha512Hash).sum(dst: [byte]) -> [byte] {
    return h.sum_inner(dst)
}

export function (mutable h: &Sha512Hash).write(p: [byte]) -> (integer, Error) {
    if p.length() > 0 and c::goboringcrypto_sha512_update(h.noescape_ctx(), (&(*addr(p))) as unsafe::Pointer, c::size_t(p.length())) == 0 {
        panic("boringcrypto: SHA512_Update failed")
    }
    return (p.length(), nil)
}

function (h0: &Sha512Hash).sum_inner(dst: [byte]) -> [byte] {
    let mutable h = *h0
    if c::goboringcrypto_sha512_final((*c::uint8_t)(noescape((&h.out[0]) as unsafe::Pointer)), h.noescape_ctx()) == 0 {
        panic("boringcrypto: SHA512_Final failed")
    }
    return dst.extend(h.out[..])
}

struct Sha512Ctx {
    h: [uint64; 8],
    nl: uint64,
    nh: uint64,
    x: [byte; 128],
    nx: uint32,
}

const MAGIC384 = "sha\x04"

const MAGIC512_224 = "sha\x05"

const MAGIC512_256 = "sha\x06"

const MAGIC512 = "sha\x07"

const MARSHALED_SIZE512 = MAGIC512.length() + 8 * 8 + 128 + 8

export function (mutable h: &Sha384Hash).marshal_binary() -> ([byte], Error) {
    return h.append_binary(([byte])::with_capacity(MARSHALED_SIZE512))
}

export function (mutable h: &Sha384Hash).append_binary(mutable b: [byte]) -> ([byte], Error) {
    let d = (&h.ctx) as unsafe::Pointer as &Sha512Ctx
    b = b.extend(MAGIC384)
    b = byteorder::be_append_uint64(b, d.h[0])
    b = byteorder::be_append_uint64(b, d.h[1])
    b = byteorder::be_append_uint64(b, d.h[2])
    b = byteorder::be_append_uint64(b, d.h[3])
    b = byteorder::be_append_uint64(b, d.h[4])
    b = byteorder::be_append_uint64(b, d.h[5])
    b = byteorder::be_append_uint64(b, d.h[6])
    b = byteorder::be_append_uint64(b, d.h[7])
    b = b.extend(d.x[..<d.nx])
    b = b.extend(([byte])::with_length(d.x.length() - (d.nx as integer)))
    b = byteorder::be_append_uint64(b, (d.nl >> 3) | (d.nh << 61))
    return (b, nil)
}

export function (mutable h: &Sha512Hash).marshal_binary() -> ([byte], Error) {
    return h.append_binary(([byte])::with_capacity(MARSHALED_SIZE512))
}

export function (mutable h: &Sha512Hash).append_binary(mutable b: [byte]) -> ([byte], Error) {
    let d = (&h.ctx) as unsafe::Pointer as &Sha512Ctx
    b = b.extend(MAGIC512)
    b = byteorder::be_append_uint64(b, d.h[0])
    b = byteorder::be_append_uint64(b, d.h[1])
    b = byteorder::be_append_uint64(b, d.h[2])
    b = byteorder::be_append_uint64(b, d.h[3])
    b = byteorder::be_append_uint64(b, d.h[4])
    b = byteorder::be_append_uint64(b, d.h[5])
    b = byteorder::be_append_uint64(b, d.h[6])
    b = byteorder::be_append_uint64(b, d.h[7])
    b = b.extend(d.x[..<d.nx])
    b = b.extend(([byte])::with_length(d.x.length() - (d.nx as integer)))
    b = byteorder::be_append_uint64(b, (d.nl >> 3) | (d.nh << 61))
    return (b, nil)
}

export function (mutable h: &Sha384Hash).unmarshal_binary(mutable b: [byte]) -> Error {
    if b.length() < MAGIC512.length() {
        return errors::new("crypto/sha512: invalid hash state identifier")
    }
    if b[..<MAGIC384.length()] as string != MAGIC384 {
        return errors::new("crypto/sha512: invalid hash state identifier")
    }
    if b.length() != MARSHALED_SIZE512 {
        return errors::new("crypto/sha512: invalid hash state size")
    }
    let mutable d = (&h.ctx) as unsafe::Pointer as &Sha512Ctx
    b = b[MAGIC512.length()..]
    (b, d.h[0]) = consume_uint64(b)
    (b, d.h[1]) = consume_uint64(b)
    (b, d.h[2]) = consume_uint64(b)
    (b, d.h[3]) = consume_uint64(b)
    (b, d.h[4]) = consume_uint64(b)
    (b, d.h[5]) = consume_uint64(b)
    (b, d.h[6]) = consume_uint64(b)
    (b, d.h[7]) = consume_uint64(b)
    b = b[d.x[..].copy_from(b)..]
    let mutable n: uint64 = 0
    (b, n) = consume_uint64(b)
    d.nl = n << 3
    d.nh = n >> 61
    d.nx = (n as uint32) % 128
    return nil
}

export function (mutable h: &Sha512Hash).unmarshal_binary(mutable b: [byte]) -> Error {
    if b.length() < MAGIC512.length() {
        return errors::new("crypto/sha512: invalid hash state identifier")
    }
    if b[..<MAGIC512.length()] as string != MAGIC512 {
        return errors::new("crypto/sha512: invalid hash state identifier")
    }
    if b.length() != MARSHALED_SIZE512 {
        return errors::new("crypto/sha512: invalid hash state size")
    }
    let mutable d = (&h.ctx) as unsafe::Pointer as &Sha512Ctx
    b = b[MAGIC512.length()..]
    (b, d.h[0]) = consume_uint64(b)
    (b, d.h[1]) = consume_uint64(b)
    (b, d.h[2]) = consume_uint64(b)
    (b, d.h[3]) = consume_uint64(b)
    (b, d.h[4]) = consume_uint64(b)
    (b, d.h[5]) = consume_uint64(b)
    (b, d.h[6]) = consume_uint64(b)
    (b, d.h[7]) = consume_uint64(b)
    b = b[d.x[..].copy_from(b)..]
    let mutable n: uint64 = 0
    (b, n) = consume_uint64(b)
    d.nl = n << 3
    d.nh = n >> 61
    d.nx = (n as uint32) % 128
    return nil
}

function consume_uint64(b: [byte]) -> ([byte], uint64) {
    return (b[8..], byteorder::be_uint64(b))
}

function consume_uint32(b: [byte]) -> ([byte], uint32) {
    return (b[4..], byteorder::be_uint32(b))
}
