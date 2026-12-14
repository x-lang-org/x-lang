// Copyright 2009 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// Package sha256 implements the SHA-224 and SHA-256 hash algorithms as defined
// in FIPS 180-4.

// Translated from go1.27.5 src/crypto/internal/fips140/sha256/sha256.go
module sha256

import crypto.internal.fips140
import crypto.internal.fips140deps.byteorder
import errors
import hash
import unsafe as _

// The size of a SHA-256 checksum in bytes.
const SIZE = 32

// The size of a SHA-224 checksum in bytes.
const SIZE224 = 28

// The block size of SHA-256 and SHA-224 in bytes.
const BLOCK_SIZE = 64

// The maximum number of bytes that can be passed to block(). The limit exists
// because implementations that rely on assembly routines are not preemptible.
const MAX_ASM_ITERS = 1024

const MAX_ASM_SIZE = BLOCK_SIZE * MAX_ASM_ITERS

const CHUNK = 64

const INIT0 = 0x6A09E667

const INIT1 = 0xBB67AE85

const INIT2 = 0x3C6EF372

const INIT3 = 0xA54FF53A

const INIT4 = 0x510E527F

const INIT5 = 0x9B05688C

const INIT6 = 0x1F83D9AB

const INIT7 = 0x5BE0CD19

const INIT0_224 = 0xC1059ED8

const INIT1_224 = 0x367CD507

const INIT2_224 = 0x3070DD17

const INIT3_224 = 0xF70E5939

const INIT4_224 = 0xFFC00B31

const INIT5_224 = 0x68581511

const INIT6_224 = 0x64F98FA7

const INIT7_224 = 0xBEFA4FA4

// Digest is a SHA-224 or SHA-256 `hash::Hash` implementation.
export struct Digest {
    h: [uint32; 8],
    x: [byte; CHUNK],
    nx: integer,
    len: uint64,
    is224: boolean,
}

const MAGIC224 = "sha\x02"

const MAGIC256 = "sha\x03"

const MARSHALED_SIZE = MAGIC256.length() + 8 * 4 + CHUNK + 8

export function (mutable d: &Digest).marshal_binary() -> ([byte], Error) {
    return d.append_binary(([byte])::with_capacity(MARSHALED_SIZE))
}

export function (d: &Digest).append_binary(mutable b: [byte]) -> ([byte], Error) {
    if d.is224 {
        b = b.extend(MAGIC224)
    } else {
        b = b.extend(MAGIC256)
    }
    b = byteorder::be_append_uint32(b, d.h[0])
    b = byteorder::be_append_uint32(b, d.h[1])
    b = byteorder::be_append_uint32(b, d.h[2])
    b = byteorder::be_append_uint32(b, d.h[3])
    b = byteorder::be_append_uint32(b, d.h[4])
    b = byteorder::be_append_uint32(b, d.h[5])
    b = byteorder::be_append_uint32(b, d.h[6])
    b = byteorder::be_append_uint32(b, d.h[7])
    b = b.extend(d.x[..<d.nx])
    b = b.extend(([byte])::with_length(d.x.length() - d.nx))
    b = byteorder::be_append_uint64(b, d.len)
    return (b, nil)
}

export function (mutable d: &Digest).unmarshal_binary(mutable b: [byte]) -> Error {
    if b.length() < MAGIC224.length() or (d.is224 and b[..<MAGIC224.length()] as string != MAGIC224) or (not d.is224 and b[..<MAGIC256.length()] as string != MAGIC256) {
        return errors::new("crypto/sha256: invalid hash state identifier")
    }
    if b.length() != MARSHALED_SIZE {
        return errors::new("crypto/sha256: invalid hash state size")
    }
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
    (b, d.len) = consume_uint64(b)
    d.nx = (d.len % CHUNK) as integer
    return nil
}

//go:linkname consume_uint64 crypto/internal/fips140/sha256.consumeUint64
function consume_uint64(b: [byte]) -> ([byte], uint64) {
    return (b[8..], byteorder::be_uint64(b))
}

//go:linkname consume_uint32 crypto/internal/fips140/sha256.consumeUint32
function consume_uint32(b: [byte]) -> ([byte], uint32) {
    return (b[4..], byteorder::be_uint32(b))
}

export function (d: &Digest).clone() -> (hash::Cloner, Error) {
    let mutable r = *d
    return (&r, nil)
}

export function (mutable d: &Digest).reset() {
    if not d.is224 {
        d.h[0] = INIT0
        d.h[1] = INIT1
        d.h[2] = INIT2
        d.h[3] = INIT3
        d.h[4] = INIT4
        d.h[5] = INIT5
        d.h[6] = INIT6
        d.h[7] = INIT7
    } else {
        d.h[0] = INIT0_224
        d.h[1] = INIT1_224
        d.h[2] = INIT2_224
        d.h[3] = INIT3_224
        d.h[4] = INIT4_224
        d.h[5] = INIT5_224
        d.h[6] = INIT6_224
        d.h[7] = INIT7_224
    }
    d.nx = 0
    d.len = 0
}

//go:linkname new crypto/internal/fips140/sha256.New
// new returns a new Digest computing the SHA-256 hash.
export function new() -> &Digest {
    let mutable d = &Digest {}
    d.reset()
    return d
}

//go:linkname new224 crypto/internal/fips140/sha256.New224
// new224 returns a new Digest computing the SHA-224 hash.
export function new224() -> &Digest {
    let mutable d = &Digest {}
    d.is224 = true
    d.reset()
    return d
}

export function (d: &Digest).size() -> integer {
    if not d.is224 {
        return SIZE
    }
    return SIZE224
}

export function (d: &Digest).block_size() -> integer {
    return BLOCK_SIZE
}

export function (mutable d: &Digest).write(mutable p: [byte]) -> (integer, Error) {
    let mutable nn: integer = 0
    let err: Error = nil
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
        let mutable n = p.length() & ~(CHUNK - 1)
        while n > MAX_ASM_SIZE {
            block(d, p[..<MAX_ASM_SIZE])
            p = p[MAX_ASM_SIZE..]
            n -= MAX_ASM_SIZE
        }
        block(d, p[..<n])
        p = p[n..]
    }
    if p.length() > 0 {
        d.nx = d.x[..].copy_from(p)
    }
    return (nn, err)
}

export function (d: &Digest).sum(in: [byte]) -> [byte] {
    fips140::record_approved()
    let mutable d0 = *d
    let hash = d0.check_sum()
    if d0.is224 {
        return in.extend(hash[..<SIZE224])
    }
    return in.extend(hash[..])
}

function (mutable d: &Digest).check_sum() -> [byte; SIZE] {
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
    byteorder::be_put_uint64(padlen[t + 0..], len)
    d.write(padlen)
    if d.nx != 0 {
        panic("d.nx != 0")
    }
    let digest: [byte; SIZE] = ([byte; 32])::zero()
    byteorder::be_put_uint32(digest[0..], d.h[0])
    byteorder::be_put_uint32(digest[4..], d.h[1])
    byteorder::be_put_uint32(digest[8..], d.h[2])
    byteorder::be_put_uint32(digest[12..], d.h[3])
    byteorder::be_put_uint32(digest[16..], d.h[4])
    byteorder::be_put_uint32(digest[20..], d.h[5])
    byteorder::be_put_uint32(digest[24..], d.h[6])
    if not d.is224 {
        byteorder::be_put_uint32(digest[28..], d.h[7])
    }
    return digest
}
