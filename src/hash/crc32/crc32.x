// Copyright 2009 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// Package crc32 implements the 32-bit cyclic redundancy check, or CRC-32,
// checksum. See https://en.wikipedia.org/wiki/Cyclic_redundancy_check for
// information.
//
// Polynomials are represented in LSB-first form also known as reversed representation.
//
// See https://en.wikipedia.org/wiki/Mathematics_of_cyclic_redundancy_checks#Reversed_representations_and_reciprocal_polynomials
// for information.

// Translated from go1.27.5 src/hash/crc32/crc32.go
module crc32

import errors
import hash
import internal.byteorder
import sync
import sync.atomic
import unsafe as _

// The size of a CRC-32 checksum in bytes.
export const SIZE = 4

// IEEE is by far and away the most common CRC-32 polynomial.
// Used by ethernet (IEEE 802.3), v.42, fddi, gzip, zip, png, ...
export const IEEE = 0xedb88320

// Castagnoli's polynomial, used in iSCSI.
// Has better error detection characteristics than IEEE.
// https://dx.doi.org/10.1109/26.231911
export const CASTAGNOLI = 0x82f63b78

// Koopman's polynomial.
// Also has better error detection characteristics than IEEE.
// https://dx.doi.org/10.1109/DSN.2002.1028931
export const KOOPMAN = 0xeb31d82e

// Table is a 256-word table representing the polynomial for efficient processing.
export type Table = [uint32; 256]

//go:linkname castagnoli_table hash/crc32.castagnoliTable
// castagnoli_table points to a lazily initialized Table for the Castagnoli
// polynomial. MakeTable will always return this value when asked to make a
// Castagnoli table so we can compare against it to find when the caller is
// using this polynomial.
let mutable castagnoli_table: &Table

//go:linkname castagnoli_table8 hash/crc32.castagnoliTable8
let mutable castagnoli_table8: &Slicing8Table

//go:linkname update_castagnoli hash/crc32.updateCastagnoli
let mutable update_castagnoli: (uint32, [byte]) -> uint32

//go:linkname have_castagnoli hash/crc32.haveCastagnoli
let mutable have_castagnoli: atomic::Bool

//go:linkname castagnoli_init_once hash/crc32.castagnoliInitOnce
let castagnoli_init_once = sync::once_func(function() {
    castagnoli_table = simple_make_table(CASTAGNOLI)
    if arch_available_castagnoli() {
        arch_init_castagnoli()
        update_castagnoli = arch_update_castagnoli
    } else {
        castagnoli_table8 = slicing_make_table(CASTAGNOLI)
        update_castagnoli = function(crc: uint32, p: [byte]) -> uint32 {
            return slicing_update(crc, castagnoli_table8, p)
        }
    }
    have_castagnoli.store(true)
})

//go:linkname ieee_table hash/crc32.IEEETable
// ieee_table is the table for the `IEEE` polynomial.
export let ieee_table = simple_make_table(IEEE)

//go:linkname ieee_table8 hash/crc32.ieeeTable8
// ieee_table8 is the slicing8Table for IEEE
let mutable ieee_table8: &Slicing8Table

//go:linkname update_ieee hash/crc32.updateIEEE
let mutable update_ieee: (uint32, [byte]) -> uint32

//go:linkname ieee_init_once hash/crc32.ieeeInitOnce
let ieee_init_once = sync::once_func(function() {
    if arch_available_ieee() {
        arch_init_ieee()
        update_ieee = arch_update_ieee
    } else {
        ieee_table8 = slicing_make_table(IEEE)
        update_ieee = function(crc: uint32, p: [byte]) -> uint32 {
            return slicing_update(crc, ieee_table8, p)
        }
    }
})

//go:linkname make_table hash/crc32.MakeTable
// make_table returns a `Table` constructed from the specified polynomial.
// The contents of this `Table` must not be modified.
export function make_table(poly: uint32) -> &Table {
    when poly is {
        IEEE => {
            ieee_init_once()
            return ieee_table
        }
        CASTAGNOLI => {
            castagnoli_init_once()
            return castagnoli_table
        }
        _ => {
            return simple_make_table(poly)
        }
    }
}

// Digest represents the partial evaluation of a checksum.
struct Digest {
    crc: uint32,
    tab: &Table,
}

//go:linkname new hash/crc32.New
// new creates a new `hash::Hash32` computing the CRC-32 checksum using the
// polynomial represented by the `Table`. Its Sum method will lay the
// value out in big-endian byte order. The returned Hash32 also
// implements [encoding.BinaryMarshaler] and [encoding.BinaryUnmarshaler] to
// marshal and unmarshal the internal state of the hash.
export function new(tab: &Table) -> hash::Hash32 {
    if tab == ieee_table {
        ieee_init_once()
    }
    return &Digest { crc: 0, tab: tab }
}

//go:linkname new_ieee hash/crc32.NewIEEE
// new_ieee creates a new `hash::Hash32` computing the CRC-32 checksum using
// the `IEEE` polynomial. Its Sum method will lay the value out in
// big-endian byte order. The returned Hash32 also implements
// [encoding.BinaryMarshaler] and [encoding.BinaryUnmarshaler] to marshal
// and unmarshal the internal state of the hash.
export function new_ieee() -> hash::Hash32 {
    return new(ieee_table)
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

const MAGIC = "crc\x01"

const MARSHALED_SIZE = MAGIC.length() + 4 + 4

export function (d: &Digest).append_binary(mutable b: [byte]) -> ([byte], Error) {
    b = b.extend(MAGIC)
    b = byteorder::be_append_uint32(b, table_sum(d.tab))
    b = byteorder::be_append_uint32(b, d.crc)
    return (b, nil)
}

export function (mutable d: &Digest).marshal_binary() -> ([byte], Error) {
    return d.append_binary(([byte])::with_capacity(MARSHALED_SIZE))
}

export function (mutable d: &Digest).unmarshal_binary(b: [byte]) -> Error {
    if b.length() < MAGIC.length() or b[..<MAGIC.length()] as string != MAGIC {
        return errors::new("hash/crc32: invalid hash state identifier")
    }
    if b.length() != MARSHALED_SIZE {
        return errors::new("hash/crc32: invalid hash state size")
    }
    if table_sum(d.tab) != byteorder::be_uint32(b[4..]) {
        return errors::new("hash/crc32: tables do not match")
    }
    d.crc = byteorder::be_uint32(b[8..])
    return nil
}

export function (d: &Digest).clone() -> (hash::Cloner, Error) {
    let mutable r = *d
    return (&r, nil)
}

//go:linkname update_inner hash/crc32.update
function update_inner(crc: uint32, tab: &Table, p: [byte], check_init_ieee: boolean) -> uint32 {
    when {
        have_castagnoli.load() and tab == castagnoli_table => {
            return update_castagnoli(crc, p)
        }
        tab == ieee_table => {
            if check_init_ieee {
                ieee_init_once()
            }
            return update_ieee(crc, p)
        }
        _ => {
            return simple_update(crc, tab, p)
        }
    }
}

//go:linkname update hash/crc32.Update
// update returns the result of adding the bytes in p to the crc.
export function update(crc: uint32, tab: &Table, p: [byte]) -> uint32 {
    return update_inner(crc, tab, p, true)
}

export function (mutable d: &Digest).write(p: [byte]) -> (integer, Error) {
    d.crc = update_inner(d.crc, d.tab, p, false)
    return (p.length(), nil)
}

export function (d: &Digest).sum32() -> uint32 {
    return d.crc
}

export function (mutable d: &Digest).sum(in: [byte]) -> [byte] {
    let s = d.sum32()
    return in.appending_all([(s >> 24) as byte, (s >> 16) as byte, (s >> 8) as byte, s as byte])
}

//go:linkname checksum hash/crc32.Checksum
// checksum returns the CRC-32 checksum of data
// using the polynomial represented by the `Table`.
export function checksum(data: [byte], tab: &Table) -> uint32 {
    return update(0, tab, data)
}

//go:linkname checksum_ieee hash/crc32.ChecksumIEEE
// checksum_ieee returns the CRC-32 checksum of data
// using the `IEEE` polynomial.
export function checksum_ieee(data: [byte]) -> uint32 {
    ieee_init_once()
    return update_ieee(0, data)
}

//go:linkname table_sum hash/crc32.tableSum
// table_sum returns the IEEE checksum of table t.
function table_sum(t: &Table) -> uint32 {
    let a: [byte; 1024] = ([byte; 1024])::zero()
    let mutable b = a[..<0]
    if t != nil {
        for x in t {
            b = byteorder::be_append_uint32(b, x)
        }
    }
    return checksum_ieee(b)
}
