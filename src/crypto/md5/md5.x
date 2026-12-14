// Copyright 2009 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
//go:generate go run gen.go -output md5block.go
// Package md5 implements the MD5 hash algorithm as defined in RFC 1321.
//
// MD5 is cryptographically broken and should not be used for secure
// applications.

// Translated from go1.27.5 src/crypto/md5/md5.go
module md5

import crypto
import crypto.internal.fips140only
import errors
import hash
import internal.byteorder
import unsafe as _

function init() {
    crypto::register_hash(crypto::MD5, new)
}

// The size of an MD5 checksum in bytes.
export const SIZE = 16

// The blocksize of MD5 in bytes.
export const BLOCK_SIZE = 64

// The maximum number of bytes that can be passed to block(). The limit exists
// because implementations that rely on assembly routines are not preemptible.
const MAX_ASM_ITERS = 1024

const MAX_ASM_SIZE = BLOCK_SIZE * MAX_ASM_ITERS

const INIT0 = 0x67452301

const INIT1 = 0xEFCDAB89

const INIT2 = 0x98BADCFE

const INIT3 = 0x10325476

// Digest represents the partial evaluation of a checksum.
struct Digest {
    s: [uint32; 4],
    x: [byte; BLOCK_SIZE],
    nx: integer,
    len: uint64,
}

export function (mutable d: &Digest).reset() {
    d.s[0] = INIT0
    d.s[1] = INIT1
    d.s[2] = INIT2
    d.s[3] = INIT3
    d.nx = 0
    d.len = 0
}

const MAGIC = "md5\x01"

const MARSHALED_SIZE = MAGIC.length() + 4 * 4 + BLOCK_SIZE + 8

export function (mutable d: &Digest).marshal_binary() -> ([byte], Error) {
    return d.append_binary(([byte])::with_capacity(MARSHALED_SIZE))
}

export function (d: &Digest).append_binary(mutable b: [byte]) -> ([byte], Error) {
    b = b.extend(MAGIC)
    b = byteorder::be_append_uint32(b, d.s[0])
    b = byteorder::be_append_uint32(b, d.s[1])
    b = byteorder::be_append_uint32(b, d.s[2])
    b = byteorder::be_append_uint32(b, d.s[3])
    b = b.extend(d.x[..<d.nx])
    b = b.extend(([byte])::with_length(d.x.length() - d.nx))
    b = byteorder::be_append_uint64(b, d.len)
    return (b, nil)
}

export function (mutable d: &Digest).unmarshal_binary(mutable b: [byte]) -> Error {
    if b.length() < MAGIC.length() or b[..<MAGIC.length()] as string != MAGIC {
        return errors::new("crypto/md5: invalid hash state identifier")
    }
    if b.length() != MARSHALED_SIZE {
        return errors::new("crypto/md5: invalid hash state size")
    }
    b = b[MAGIC.length()..]
    (b, d.s[0]) = consume_uint32(b)
    (b, d.s[1]) = consume_uint32(b)
    (b, d.s[2]) = consume_uint32(b)
    (b, d.s[3]) = consume_uint32(b)
    b = b[d.x[..].copy_from(b)..]
    (b, d.len) = consume_uint64(b)
    d.nx = (d.len % BLOCK_SIZE) as integer
    return nil
}

//go:linkname consume_uint64 crypto/md5.consumeUint64
function consume_uint64(b: [byte]) -> ([byte], uint64) {
    return (b[8..], byteorder::be_uint64(b[0..<8]))
}

//go:linkname consume_uint32 crypto/md5.consumeUint32
function consume_uint32(b: [byte]) -> ([byte], uint32) {
    return (b[4..], byteorder::be_uint32(b[0..<4]))
}

export function (d: &Digest).clone() -> (hash::Cloner, Error) {
    let mutable r = *d
    return (&r, nil)
}

//go:linkname new crypto/md5.New
// new returns a new `hash::Hash` computing the MD5 checksum. The Hash
// also implements [encoding.BinaryMarshaler], [encoding.BinaryAppender] and
// [encoding.BinaryUnmarshaler] to marshal and unmarshal the internal
// state of the hash.
export function new() -> hash::Hash {
    let mutable d = &Digest {}
    d.reset()
    return d
}

export function (d: &Digest).size() -> integer {
    return SIZE
}

export function (d: &Digest).block_size() -> integer {
    return BLOCK_SIZE
}

export function (mutable d: &Digest).write(mutable p: [byte]) -> (integer, Error) {
    let mutable nn: integer = 0
    let err: Error = nil
    if fips140only::enforced() {
        return (0, errors::new("crypto/md5: use of MD5 is not allowed in FIPS 140-only mode"))
    }
    nn = p.length()
    d.len += nn as uint64
    if d.nx > 0 {
        let n = d.x[d.nx..].copy_from(p)
        d.nx += n
        if d.nx == BLOCK_SIZE {
            if HAVE_ASM {
                block(d, d.x[..])
            } else {
                block_generic(d, d.x[..])
            }
            d.nx = 0
        }
        p = p[n..]
    }
    if p.length() >= BLOCK_SIZE {
        let mutable n = p.length() & ~(BLOCK_SIZE - 1)
        if HAVE_ASM {
            while n > MAX_ASM_SIZE {
                block(d, p[..<MAX_ASM_SIZE])
                p = p[MAX_ASM_SIZE..]
                n -= MAX_ASM_SIZE
            }
            block(d, p[..<n])
        } else {
            block_generic(d, p[..<n])
        }
        p = p[n..]
    }
    if p.length() > 0 {
        d.nx = d.x[..].copy_from(p)
    }
    return (nn, err)
}

export function (d: &Digest).sum(in: [byte]) -> [byte] {
    let mutable d0 = *d
    let hash = d0.check_sum()
    return in.extend(hash[..])
}

function (mutable d: &Digest).check_sum() -> [byte; SIZE] {
    if fips140only::enforced() {
        panic("crypto/md5: use of MD5 is not allowed in FIPS 140-only mode")
    }
    let tmp = ([byte; 1 + 63 + 8]) { 0x80 }
    let pad = (55 - d.len) % 64
    byteorder::le_put_uint64(tmp[1 + pad..], d.len << 3)
    d.write(tmp[..<1 + pad + 8])
    if d.nx != 0 {
        panic("d.nx != 0")
    }
    let digest: [byte; SIZE] = ([byte; 16])::zero()
    byteorder::le_put_uint32(digest[0..], d.s[0])
    byteorder::le_put_uint32(digest[4..], d.s[1])
    byteorder::le_put_uint32(digest[8..], d.s[2])
    byteorder::le_put_uint32(digest[12..], d.s[3])
    return digest
}

//go:linkname sum crypto/md5.Sum
// sum returns the MD5 checksum of the data.
export function sum(data: [byte]) -> [byte; SIZE] {
    let mutable d = Digest {}
    d.reset()
    d.write(data)
    return d.check_sum()
}
