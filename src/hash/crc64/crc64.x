// Copyright 2009 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// Package crc64 implements the 64-bit cyclic redundancy check, or CRC-64,
// checksum. See https://en.wikipedia.org/wiki/Cyclic_redundancy_check for
// information.

// Translated from go1.27.5 src/hash/crc64/crc64.go
module crc64

import errors
import hash
import internal.byteorder
import sync

// The size of a CRC-64 checksum in bytes.
export const SIZE = 8

// The ISO polynomial, defined in ISO 3309 and used in HDLC.
export const ISO = 0xD800000000000000

// The ECMA polynomial, defined in ECMA 182.
export const ECMA = 0xC96C5795D7870F42

// Table is a 256-word table representing the polynomial for efficient processing.
export type Table = [uint64; 256]

let mutable slicing8_table_iso: &[Table; 8] = nil

let mutable slicing8_table_ecma: &[Table; 8] = nil

let build_slicing8_tables_once = sync::once_func(build_slicing8_tables)

function build_slicing8_tables() {
    slicing8_table_iso = make_slicing_by8_table(make_table_inner(ISO))
    slicing8_table_ecma = make_slicing_by8_table(make_table_inner(ECMA))
}

// make_table returns a `Table` constructed from the specified polynomial.
// The contents of this `Table` must not be modified.
export function make_table(poly: uint64) -> &Table {
    build_slicing8_tables_once()
    when poly is {
        ISO => {
            return &slicing8_table_iso[0]
        }
        ECMA => {
            return &slicing8_table_ecma[0]
        }
        _ => {
            return make_table_inner(poly)
        }
    }
}

function make_table_inner(poly: uint64) -> &Table {
    let mutable t = &Table::zero()
    {
        let mutable i = 0
        while i < 256 {
            let mutable crc = i as uint64
            {
                let mutable j = 0
                while j < 8 {
                    if crc & 1 == 1 {
                        crc = (crc >> 1) ^ poly
                    } else {
                        crc >>= 1
                    }
                    j += 1
                }
            }
            t[i] = crc
            i += 1
        }
    }
    return t
}

function make_slicing_by8_table(t: &Table) -> &[Table; 8] {
    let mutable helper_table: [Table; 8] = ([Table; 8])::zero()
    helper_table[0] = *t
    {
        let mutable i = 0
        while i < 256 {
            let mutable crc = t[i]
            {
                let mutable j = 1
                while j < 8 {
                    crc = t[crc & 0xff] ^ (crc >> 8)
                    helper_table[j][i] = crc
                    j += 1
                }
            }
            i += 1
        }
    }
    return &helper_table
}

// Digest represents the partial evaluation of a checksum.
struct Digest {
    crc: uint64,
    tab: &Table,
}

// new creates a new hash.Hash64 computing the CRC-64 checksum using the
// polynomial represented by the `Table`. Its Sum method will lay the
// value out in big-endian byte order. The returned Hash64 also
// implements [encoding.BinaryMarshaler] and [encoding.BinaryUnmarshaler] to
// marshal and unmarshal the internal state of the hash.
export function new(tab: &Table) -> hash::Hash64 {
    return &Digest { crc: 0, tab: tab }
}

export function (d: &Digest).size() -> integer {
    return SIZE
}

export function (d: &Digest).block_size() -> integer {
    return 1
}

export function (mutable d: &Digest).reset() {
    d.crc = 0
}

const MAGIC = "crc\x02"

const MARSHALED_SIZE = MAGIC.length() + 8 + 8

export function (d: &Digest).append_binary(mutable b: [byte]) -> ([byte], Error) {
    b = b.extend(MAGIC)
    b = byteorder::be_append_uint64(b, table_sum(d.tab))
    b = byteorder::be_append_uint64(b, d.crc)
    return (b, nil)
}

export function (mutable d: &Digest).marshal_binary() -> ([byte], Error) {
    return d.append_binary(([byte])::with_capacity(MARSHALED_SIZE))
}

export function (mutable d: &Digest).unmarshal_binary(b: [byte]) -> Error {
    if b.length() < MAGIC.length() or b[..<MAGIC.length()] as string != MAGIC {
        return errors::new("hash/crc64: invalid hash state identifier")
    }
    if b.length() != MARSHALED_SIZE {
        return errors::new("hash/crc64: invalid hash state size")
    }
    if table_sum(d.tab) != byteorder::be_uint64(b[4..]) {
        return errors::new("hash/crc64: tables do not match")
    }
    d.crc = byteorder::be_uint64(b[12..])
    return nil
}

export function (d: &Digest).clone() -> (hash::Cloner, Error) {
    let mutable r = *d
    return (&r, nil)
}

function update_inner(mutable crc: uint64, tab: &Table, mutable p: [byte]) -> uint64 {
    build_slicing8_tables_once()
    crc = ~crc
    while p.length() >= 64 {
        let mutable helper_table: &[Table; 8] = nil
        if *tab == slicing8_table_ecma[0] {
            helper_table = slicing8_table_ecma
        } else if *tab == slicing8_table_iso[0] {
            helper_table = slicing8_table_iso
        } else if p.length() >= 2048 {
            helper_table = make_slicing_by8_table(tab)
        } else {
            break
        }
        while p.length() > 8 {
            crc ^= byteorder::le_uint64(p)
            crc = helper_table[7][crc & 0xff] ^ helper_table[6][(crc >> 8) & 0xff] ^ helper_table[5][(crc >> 16) & 0xff] ^ helper_table[4][(crc >> 24) & 0xff] ^ helper_table[3][(crc >> 32) & 0xff] ^ helper_table[2][(crc >> 40) & 0xff] ^ helper_table[1][(crc >> 48) & 0xff] ^ helper_table[0][crc >> 56]
            p = p[8..]
        }
    }
    for v in p {
        crc = tab[(crc as byte) ^ v] ^ (crc >> 8)
    }
    return ~crc
}

// update returns the result of adding the bytes in p to the crc.
export function update(crc: uint64, tab: &Table, p: [byte]) -> uint64 {
    return update_inner(crc, tab, p)
}

export function (mutable d: &Digest).write(p: [byte]) -> (integer, Error) {
    d.crc = update_inner(d.crc, d.tab, p)
    return (p.length(), nil)
}

export function (d: &Digest).sum64() -> uint64 {
    return d.crc
}

export function (mutable d: &Digest).sum(in: [byte]) -> [byte] {
    let s = d.sum64()
    return in.appending_all([
        (s >> 56) as byte, (s >> 48) as byte, (s >> 40) as byte, (s >> 32) as byte,
        (s >> 24) as byte, (s >> 16) as byte, (s >> 8) as byte, s as byte
    ])
}

// checksum returns the CRC-64 checksum of data
// using the polynomial represented by the `Table`.
export function checksum(data: [byte], tab: &Table) -> uint64 {
    return update_inner(0, tab, data)
}

// table_sum returns the ISO checksum of table t.
function table_sum(t: &Table) -> uint64 {
    let a: [byte; 2048] = ([byte; 2048])::zero()
    let mutable b = a[..<0]
    if t != nil {
        for x in t {
            b = byteorder::be_append_uint64(b, x)
        }
    }
    return checksum(b, make_table(ISO))
}
