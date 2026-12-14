// Copyright 2009 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// Package adler32 implements the Adler-32 checksum.
//
// It is defined in RFC 1950:
//
//	Adler-32 is composed of two sums accumulated per byte: s1 is
//	the sum of all bytes, s2 is the sum of all s1 values. Both sums
//	are done modulo 65521. s1 is initialized to 1, s2 to zero.  The
//	Adler-32 checksum is stored as s2*65536 + s1 in most-
//	significant-byte first (network) order.

// Translated from go1.27.5 src/hash/adler32/adler32.go
module adler32

import errors
import hash
import internal.byteorder

// MOD is the largest prime that is less than 65536.
const MOD = 65521

// NMAX is the largest n such that
// 255 * n * (n+1) / 2 + (n+1) * (mod-1) <= 2^32-1.
// It is mentioned in RFC 1950 (search for "5552").
const NMAX = 5552

// The size of an Adler-32 checksum in bytes.
export const SIZE = 4

// Digest represents the partial evaluation of a checksum.
// The low 16 bits are s1, the high 16 bits are s2.
type Digest = uint32

export function (mutable d: &Digest).reset() {
    *d = 1
}

// new returns a new hash.Hash32 computing the Adler-32 checksum. Its
// Sum method will lay the value out in big-endian byte order. The
// returned Hash32 also implements [encoding.BinaryMarshaler] and
// [encoding.BinaryUnmarshaler] to marshal and unmarshal the internal
// state of the hash.
export function new() -> hash::Hash32 {
    let mutable d = &Digest::zero()
    d.reset()
    return d
}

export function (d: &Digest).size() -> integer {
    return SIZE
}

export function (d: &Digest).block_size() -> integer {
    return 4
}

const MAGIC = "adl\x01"

const MARSHALED_SIZE = MAGIC.length() + 4

export function (d: &Digest).append_binary(mutable b: [byte]) -> ([byte], Error) {
    b = b.extend(MAGIC)
    b = byteorder::be_append_uint32(b, (*d) as uint32)
    return (b, nil)
}

export function (mutable d: &Digest).marshal_binary() -> ([byte], Error) {
    return d.append_binary(([byte])::with_capacity(MARSHALED_SIZE))
}

export function (mutable d: &Digest).unmarshal_binary(b: [byte]) -> Error {
    if b.length() < MAGIC.length() or b[..<MAGIC.length()] as string != MAGIC {
        return errors::new("hash/adler32: invalid hash state identifier")
    }
    if b.length() != MARSHALED_SIZE {
        return errors::new("hash/adler32: invalid hash state size")
    }
    *d = byteorder::be_uint32(b[MAGIC.length()..]) as Digest
    return nil
}

export function (d: &Digest).clone() -> (hash::Cloner, Error) {
    let mutable r = *d
    return (&r, nil)
}

// Add p to the running checksum d.
function update(d: Digest, mutable p: [byte]) -> Digest {
    let mutable s1 = (d & 0xffff) as uint32
    let mutable s2 = (d >> 16) as uint32
    while p.length() > 0 {
        let mutable q: [byte] = nil
        if p.length() > NMAX {
            (p, q) = (p[..<NMAX], p[NMAX..])
        }
        while p.length() >= 4 {
            s1 += p[0] as uint32
            s2 += s1
            s1 += p[1] as uint32
            s2 += s1
            s1 += p[2] as uint32
            s2 += s1
            s1 += p[3] as uint32
            s2 += s1
            p = p[4..]
        }
        for x in p {
            s1 += x as uint32
            s2 += s1
        }
        s1 %= MOD
        s2 %= MOD
        p = q
    }
    return ((s2 << 16) | s1) as Digest
}

export function (mutable d: &Digest).write(p: [byte]) -> (integer, Error) {
    *d = update(*d, p)
    return (p.length(), nil)
}

export function (d: &Digest).sum32() -> uint32 {
    return (*d) as uint32
}

export function (d: &Digest).sum(in: [byte]) -> [byte] {
    let s = (*d) as uint32
    return in.appending_all([(s >> 24) as byte, (s >> 16) as byte, (s >> 8) as byte, s as byte])
}

// checksum returns the Adler-32 checksum of data.
export function checksum(data: [byte]) -> uint32 {
    return update(1, data) as uint32
}
