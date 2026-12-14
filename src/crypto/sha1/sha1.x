// Copyright 2009 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// Package sha1 implements the SHA-1 hash algorithm as defined in RFC 3174.
//
// SHA-1 is cryptographically broken and should not be used for secure
// applications.

// Translated from go1.27.5 src/crypto/sha1/sha1.go
module sha1

import crypto
import crypto.internal.boring
import crypto.internal.fips140only
import errors
import hash
import internal.byteorder
import unsafe as _

function init() {
    crypto::register_hash(crypto::SHA1, new)
}

// The size of a SHA-1 checksum in bytes.
export const SIZE = 20

// The blocksize of SHA-1 in bytes.
export const BLOCK_SIZE = 64

const CHUNK = 64

const INIT0 = 0x67452301

const INIT1 = 0xEFCDAB89

const INIT2 = 0x98BADCFE

const INIT3 = 0x10325476

const INIT4 = 0xC3D2E1F0

// Digest represents the partial evaluation of a checksum.
struct Digest {
    h: [uint32; 5],
    x: [byte; CHUNK],
    nx: integer,
    len: uint64,
}

const MAGIC = "sha\x01"

const MARSHALED_SIZE = MAGIC.length() + 5 * 4 + CHUNK + 8

export function (mutable d: &Digest).marshal_binary() -> ([byte], Error) {
    return d.append_binary(([byte])::with_capacity(MARSHALED_SIZE))
}

export function (d: &Digest).append_binary(mutable b: [byte]) -> ([byte], Error) {
    b = b.extend(MAGIC)
    b = byteorder::be_append_uint32(b, d.h[0])
    b = byteorder::be_append_uint32(b, d.h[1])
    b = byteorder::be_append_uint32(b, d.h[2])
    b = byteorder::be_append_uint32(b, d.h[3])
    b = byteorder::be_append_uint32(b, d.h[4])
    b = b.extend(d.x[..<d.nx])
    b = b.extend(([byte])::with_length(d.x.length() - d.nx))
    b = byteorder::be_append_uint64(b, d.len)
    return (b, nil)
}

export function (mutable d: &Digest).unmarshal_binary(mutable b: [byte]) -> Error {
    if b.length() < MAGIC.length() or b[..<MAGIC.length()] as string != MAGIC {
        return errors::new("crypto/sha1: invalid hash state identifier")
    }
    if b.length() != MARSHALED_SIZE {
        return errors::new("crypto/sha1: invalid hash state size")
    }
    b = b[MAGIC.length()..]
    (b, d.h[0]) = consume_uint32(b)
    (b, d.h[1]) = consume_uint32(b)
    (b, d.h[2]) = consume_uint32(b)
    (b, d.h[3]) = consume_uint32(b)
    (b, d.h[4]) = consume_uint32(b)
    b = b[d.x[..].copy_from(b)..]
    (b, d.len) = consume_uint64(b)
    d.nx = (d.len % CHUNK) as integer
    return nil
}

//go:linkname consume_uint64 crypto/sha1.consumeUint64
function consume_uint64(b: [byte]) -> ([byte], uint64) {
    return (b[8..], byteorder::be_uint64(b))
}

//go:linkname consume_uint32 crypto/sha1.consumeUint32
function consume_uint32(b: [byte]) -> ([byte], uint32) {
    return (b[4..], byteorder::be_uint32(b))
}

export function (d: &Digest).clone() -> (hash::Cloner, Error) {
    let mutable r = *d
    return (&r, nil)
}

export function (mutable d: &Digest).reset() {
    d.h[0] = INIT0
    d.h[1] = INIT1
    d.h[2] = INIT2
    d.h[3] = INIT3
    d.h[4] = INIT4
    d.nx = 0
    d.len = 0
}

//go:linkname new crypto/sha1.New
// new returns a new `hash::Hash` computing the SHA1 checksum. The Hash
// also implements [encoding.BinaryMarshaler], [encoding.BinaryAppender] and
// [encoding.BinaryUnmarshaler] to marshal and unmarshal the internal
// state of the hash.
export function new() -> hash::Hash {
    if boring::ENABLED {
        return boring::new_sha1()
    }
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
        return (0, errors::new("crypto/sha1: use of SHA-1 is not allowed in FIPS 140-only mode"))
    }
    boring::unreachable()
    nn = p.length()
    d.len += nn as uint64
    if d.nx > 0 {
        let n = d.x[d.nx..].copy_from(p)
        d.nx += n
        if d.nx == CHUNK {
            block(d, d.x[..])
            d.nx = 0
        }
        p = p[n..]
    }
    if p.length() >= CHUNK {
        let n = p.length() & ~(CHUNK - 1)
        block(d, p[..<n])
        p = p[n..]
    }
    if p.length() > 0 {
        d.nx = d.x[..].copy_from(p)
    }
    return (nn, err)
}

export function (d: &Digest).sum(in: [byte]) -> [byte] {
    boring::unreachable()
    let mutable d0 = *d
    let hash = d0.check_sum()
    return in.extend(hash[..])
}

function (mutable d: &Digest).check_sum() -> [byte; SIZE] {
    if fips140only::enforced() {
        panic("crypto/sha1: use of SHA-1 is not allowed in FIPS 140-only mode")
    }
    let mutable len = d.len
    let mutable tmp: [byte; 64 + 8] = ([byte; 72])::zero()
    tmp[0] = 0x80
    let mutable t: uint64 = 0
    if len % 64 < 56 {
        t = 56 - len % 64
    } else {
        t = 64 + 56 - len % 64
    }
    len <<= 3
    let padlen = tmp[..<t + 8]
    byteorder::be_put_uint64(padlen[t..], len)
    d.write(padlen)
    if d.nx != 0 {
        panic("d.nx != 0")
    }
    let digest: [byte; SIZE] = ([byte; 20])::zero()
    byteorder::be_put_uint32(digest[0..], d.h[0])
    byteorder::be_put_uint32(digest[4..], d.h[1])
    byteorder::be_put_uint32(digest[8..], d.h[2])
    byteorder::be_put_uint32(digest[12..], d.h[3])
    byteorder::be_put_uint32(digest[16..], d.h[4])
    return digest
}

// Digest.constant_time_sum computes the same result of `sum` but in constant time
export function (d: &Digest).constant_time_sum(in: [byte]) -> [byte] {
    let mutable d0 = *d
    let hash = d0.const_sum()
    return in.extend(hash[..])
}

function (mutable d: &Digest).const_sum() -> [byte; SIZE] {
    if fips140only::enforced() {
        panic("crypto/sha1: use of SHA-1 is not allowed in FIPS 140-only mode")
    }
    let mutable length: [byte; 8] = ([byte; 8])::zero()
    let l = d.len << 3
    {
        let mutable i = 0 as uint
        while i < 8 {
            length[i] = (l >> (56 - 8 * i)) as byte
            i += 1
        }
    }
    let nx = d.nx as byte
    let t = nx - 56
    let mask1b = ((t as int8) >> 7) as byte
    let mutable separator = 0x80 as byte
    {
        let mutable i = 0 as byte
        while i < CHUNK {
            let mask = (((i - nx) as int8) >> 7) as byte
            d.x[i] = (~mask & separator) | (mask & d.x[i])
            separator &= mask
            if i >= 56 {
                d.x[i] |= mask1b & length[i - 56]
            }
            i += 1
        }
    }
    block(d, d.x[..])
    let mutable digest: [byte; SIZE] = ([byte; 20])::zero()
    for (i, s) in d.h {
        digest[i * 4] = mask1b & ((s >> 24) as byte)
        digest[i * 4 + 1] = mask1b & ((s >> 16) as byte)
        digest[i * 4 + 2] = mask1b & ((s >> 8) as byte)
        digest[i * 4 + 3] = mask1b & (s as byte)
    }
    {
        let mutable i = 0 as byte
        while i < CHUNK {
            if i < 56 {
                d.x[i] = separator
                separator = 0
            } else {
                d.x[i] = length[i - 56]
            }
            i += 1
        }
    }
    block(d, d.x[..])
    for (i, s) in d.h {
        digest[i * 4] |= ~mask1b & ((s >> 24) as byte)
        digest[i * 4 + 1] |= ~mask1b & ((s >> 16) as byte)
        digest[i * 4 + 2] |= ~mask1b & ((s >> 8) as byte)
        digest[i * 4 + 3] |= ~mask1b & (s as byte)
    }
    return digest
}

//go:linkname sum crypto/sha1.Sum
// sum returns the SHA-1 checksum of the data.
export function sum(data: [byte]) -> [byte; SIZE] {
    if boring::ENABLED {
        return boring::sha1(data)
    }
    if fips140only::enforced() {
        panic("crypto/sha1: use of SHA-1 is not allowed in FIPS 140-only mode")
    }
    let mutable d = Digest {}
    d.reset()
    d.write(data)
    return d.check_sum()
}
