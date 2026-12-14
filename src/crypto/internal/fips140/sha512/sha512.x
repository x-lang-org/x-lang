// Copyright 2009 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// Package sha512 implements the SHA-384, SHA-512, SHA-512/224, and SHA-512/256
// hash algorithms as defined in FIPS 180-4.

// Translated from go1.27.5 src/crypto/internal/fips140/sha512/sha512.go
module sha512

import crypto.internal.fips140
import crypto.internal.fips140deps.byteorder
import errors
import hash
import unsafe as _

// SIZE512 is the size, in bytes, of a SHA-512 checksum.
const SIZE512 = 64

// SIZE224 is the size, in bytes, of a SHA-512/224 checksum.
const SIZE224 = 28

// SIZE256 is the size, in bytes, of a SHA-512/256 checksum.
const SIZE256 = 32

// SIZE384 is the size, in bytes, of a SHA-384 checksum.
const SIZE384 = 48

// BLOCK_SIZE is the block size, in bytes, of the SHA-512/224,
// SHA-512/256, SHA-384 and SHA-512 hash functions.
const BLOCK_SIZE = 128

const CHUNK = 128

const INIT0 = 0x6a09e667f3bcc908

const INIT1 = 0xbb67ae8584caa73b

const INIT2 = 0x3c6ef372fe94f82b

const INIT3 = 0xa54ff53a5f1d36f1

const INIT4 = 0x510e527fade682d1

const INIT5 = 0x9b05688c2b3e6c1f

const INIT6 = 0x1f83d9abfb41bd6b

const INIT7 = 0x5be0cd19137e2179

const INIT0_224 = 0x8c3d37c819544da2

const INIT1_224 = 0x73e1996689dcd4d6

const INIT2_224 = 0x1dfab7ae32ff9c82

const INIT3_224 = 0x679dd514582f9fcf

const INIT4_224 = 0x0f6d2b697bd44da8

const INIT5_224 = 0x77e36f7304c48942

const INIT6_224 = 0x3f9d85a86a1d36c8

const INIT7_224 = 0x1112e6ad91d692a1

const INIT0_256 = 0x22312194fc2bf72c

const INIT1_256 = 0x9f555fa3c84c64c2

const INIT2_256 = 0x2393b86b6f53b151

const INIT3_256 = 0x963877195940eabd

const INIT4_256 = 0x96283ee2a88effe3

const INIT5_256 = 0xbe5e1e2553863992

const INIT6_256 = 0x2b0199fc2c85b8aa

const INIT7_256 = 0x0eb72ddc81c52ca2

const INIT0_384 = 0xcbbb9d5dc1059ed8

const INIT1_384 = 0x629a292a367cd507

const INIT2_384 = 0x9159015a3070dd17

const INIT3_384 = 0x152fecd8f70e5939

const INIT4_384 = 0x67332667ffc00b31

const INIT5_384 = 0x8eb44a8768581511

const INIT6_384 = 0xdb0c2e0d64f98fa7

const INIT7_384 = 0x47b5481dbefa4fa4

// Digest is a SHA-384, SHA-512, SHA-512/224, or SHA-512/256 `hash::Hash`
// implementation.
export struct Digest {
    h: [uint64; 8],
    x: [byte; CHUNK],
    nx: integer,
    len: uint64,
    size_field: integer,
}

export function (mutable d: &Digest).reset() {
    when d.size_field is {
        SIZE384 => {
            d.h[0] = INIT0_384
            d.h[1] = INIT1_384
            d.h[2] = INIT2_384
            d.h[3] = INIT3_384
            d.h[4] = INIT4_384
            d.h[5] = INIT5_384
            d.h[6] = INIT6_384
            d.h[7] = INIT7_384
        }
        SIZE224 => {
            d.h[0] = INIT0_224
            d.h[1] = INIT1_224
            d.h[2] = INIT2_224
            d.h[3] = INIT3_224
            d.h[4] = INIT4_224
            d.h[5] = INIT5_224
            d.h[6] = INIT6_224
            d.h[7] = INIT7_224
        }
        SIZE256 => {
            d.h[0] = INIT0_256
            d.h[1] = INIT1_256
            d.h[2] = INIT2_256
            d.h[3] = INIT3_256
            d.h[4] = INIT4_256
            d.h[5] = INIT5_256
            d.h[6] = INIT6_256
            d.h[7] = INIT7_256
        }
        SIZE512 => {
            d.h[0] = INIT0
            d.h[1] = INIT1
            d.h[2] = INIT2
            d.h[3] = INIT3
            d.h[4] = INIT4
            d.h[5] = INIT5
            d.h[6] = INIT6
            d.h[7] = INIT7
        }
        _ => {
            panic("unknown size")
        }
    }
    d.nx = 0
    d.len = 0
}

const MAGIC384 = "sha\x04"

const MAGIC512_224 = "sha\x05"

const MAGIC512_256 = "sha\x06"

const MAGIC512 = "sha\x07"

const MARSHALED_SIZE = MAGIC512.length() + 8 * 8 + CHUNK + 8

export function (mutable d: &Digest).marshal_binary() -> ([byte], Error) {
    return d.append_binary(([byte])::with_capacity(MARSHALED_SIZE))
}

export function (d: &Digest).append_binary(mutable b: [byte]) -> ([byte], Error) {
    when d.size_field is {
        SIZE384 => {
            b = b.extend(MAGIC384)
        }
        SIZE224 => {
            b = b.extend(MAGIC512_224)
        }
        SIZE256 => {
            b = b.extend(MAGIC512_256)
        }
        SIZE512 => {
            b = b.extend(MAGIC512)
        }
        _ => {
            panic("unknown size")
        }
    }
    b = byteorder::be_append_uint64(b, d.h[0])
    b = byteorder::be_append_uint64(b, d.h[1])
    b = byteorder::be_append_uint64(b, d.h[2])
    b = byteorder::be_append_uint64(b, d.h[3])
    b = byteorder::be_append_uint64(b, d.h[4])
    b = byteorder::be_append_uint64(b, d.h[5])
    b = byteorder::be_append_uint64(b, d.h[6])
    b = byteorder::be_append_uint64(b, d.h[7])
    b = b.extend(d.x[..<d.nx])
    b = b.extend(([byte])::with_length(d.x.length() - d.nx))
    b = byteorder::be_append_uint64(b, d.len)
    return (b, nil)
}

export function (mutable d: &Digest).unmarshal_binary(mutable b: [byte]) -> Error {
    if b.length() < MAGIC512.length() {
        return errors::new("crypto/sha512: invalid hash state identifier")
    }
    when {
        d.size_field == SIZE384 and b[..<MAGIC384.length()] as string == MAGIC384 => {
        }
        d.size_field == SIZE224 and b[..<MAGIC512_224.length()] as string == MAGIC512_224 => {
        }
        d.size_field == SIZE256 and b[..<MAGIC512_256.length()] as string == MAGIC512_256 => {
        }
        d.size_field == SIZE512 and b[..<MAGIC512.length()] as string == MAGIC512 => {
        }
        _ => {
            return errors::new("crypto/sha512: invalid hash state identifier")
        }
    }
    if b.length() != MARSHALED_SIZE {
        return errors::new("crypto/sha512: invalid hash state size")
    }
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
    (b, d.len) = consume_uint64(b)
    d.nx = (d.len % CHUNK) as integer
    return nil
}

//go:linkname consume_uint64 crypto/internal/fips140/sha512.consumeUint64
function consume_uint64(b: [byte]) -> ([byte], uint64) {
    return (b[8..], byteorder::be_uint64(b))
}

export function (d: &Digest).clone() -> (hash::Cloner, Error) {
    let mutable r = *d
    return (&r, nil)
}

//go:linkname new crypto/internal/fips140/sha512.New
// new returns a new Digest computing the SHA-512 hash.
export function new() -> &Digest {
    let mutable d = &Digest { size_field: SIZE512 }
    d.reset()
    return d
}

//go:linkname new512_224 crypto/internal/fips140/sha512.New512_224
// new512_224 returns a new Digest computing the SHA-512/224 hash.
export function new512_224() -> &Digest {
    let mutable d = &Digest { size_field: SIZE224 }
    d.reset()
    return d
}

//go:linkname new512_256 crypto/internal/fips140/sha512.New512_256
// new512_256 returns a new Digest computing the SHA-512/256 hash.
export function new512_256() -> &Digest {
    let mutable d = &Digest { size_field: SIZE256 }
    d.reset()
    return d
}

//go:linkname new384 crypto/internal/fips140/sha512.New384
// new384 returns a new Digest computing the SHA-384 hash.
export function new384() -> &Digest {
    let mutable d = &Digest { size_field: SIZE384 }
    d.reset()
    return d
}

export function (d: &Digest).size() -> integer {
    return d.size_field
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
    fips140::record_approved()
    let mutable d0 = &Digest {}
    *d0 = *d
    let hash = d0.check_sum()
    return in.extend(hash[..<d.size_field])
}

function (mutable d: &Digest).check_sum() -> [byte; SIZE512] {
    let mutable len = d.len
    let mutable tmp: [byte; 128 + 16] = ([byte; 144])::zero()
    tmp[0] = 0x80
    let mutable t: uint64 = 0
    if len % 128 < 112 {
        t = 112 - len % 128
    } else {
        t = 128 + 112 - len % 128
    }
    len <<= 3
    let padlen = tmp[..<t + 16]
    byteorder::be_put_uint64(padlen[t + 8..], len)
    d.write(padlen)
    if d.nx != 0 {
        panic("d.nx != 0")
    }
    let digest: [byte; SIZE512] = ([byte; 64])::zero()
    byteorder::be_put_uint64(digest[0..], d.h[0])
    byteorder::be_put_uint64(digest[8..], d.h[1])
    byteorder::be_put_uint64(digest[16..], d.h[2])
    byteorder::be_put_uint64(digest[24..], d.h[3])
    byteorder::be_put_uint64(digest[32..], d.h[4])
    byteorder::be_put_uint64(digest[40..], d.h[5])
    if d.size_field != SIZE384 {
        byteorder::be_put_uint64(digest[48..], d.h[6])
        byteorder::be_put_uint64(digest[56..], d.h[7])
    }
    return digest
}
