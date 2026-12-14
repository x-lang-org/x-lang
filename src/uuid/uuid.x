// Copyright 2026 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// Package uuid provides support for generating and manipulating UUIDs.
//
// See [RFC 9562] for details.
//
// Random components of new UUIDs are generated with a
// cryptographically secure random number generator.
//
// UUIDs may be generated using various algorithms.
// The [New] function returns a new UUID generated using
// an algorithm suitable for most purposes.
//
// [RFC 9562]: https://www.rfc-editor.org/rfc/rfc9562.html

// Translated from go1.27.5 src/uuid/uuid.go
module uuid

import bytes
import cmp
import crypto.rand
import encoding.binary
import encoding.hex
import errors
import sync
import time

// A UUID is a Universally Unique Identifier as specified in RFC 9562.
// UUIDs are comparable, such as with the == operator.
export type UUID = [byte; 16]

// parse returns the UUID represented by s.
// It accepts strings in the following forms:
// f81d4fae-7dec-11d0-a765-00a0c91e6bf6
// {f81d4fae-7dec-11d0-a765-00a0c91e6bf6}
// urn:uuid:f81d4fae-7dec-11d0-a765-00a0c91e6bf6
// f81d4fae7dec11d0a76500a0c91e6bf6
// Alphabetic characters in the hexadecimal digits may be any case.
export function parse(s: string) -> (UUID, Error) {
    let mutable u: UUID = UUID::zero()
    let err = u.unmarshal_text(s as [byte])
    return (u, err)
}

// must_parse returns the UUID represented by s.
// It panics if s is not a valid string representation of a UUID as defined by `parse`.
export function must_parse(s: string) -> UUID {
    let (u, err) = parse(s)
    if err != nil {
        panic(err)
    }
    return u
}

// new returns a new UUID.
// Programs which do not have a need for a specific UUID generation algorithm should use New.
// At this time, New is equivalent to `new_v4`.
export function new() -> UUID {
    return new_v4()
}

// nil_val returns the Nil UUID 00000000-0000-0000-0000-000000000000.
// The Nil UUID is defined in [Section 5.9 of RFC 9562].
// Note that this is not the same as the Go value nil.
// [Section 5.9 of RFC 9562]: https://www.rfc-editor.org/rfc/rfc9562#section-5.9
export function nil_val() -> UUID {
    return UUID::zero()
}

// max returns the Max UUID ffffffff-ffff-ffff-ffff-ffffffffffff.
// The Max UUID is defined in [Section 5.10 of RFC 9562].
// [Section 5.10 of RFC 9562]: https://www.rfc-editor.org/rfc/rfc9562#section-5.10
export function max() -> UUID {
    return [0xff, 0xff, 0xff, 0xff, 0xff, 0xff, 0xff, 0xff, 0xff, 0xff, 0xff, 0xff, 0xff, 0xff, 0xff, 0xff]
}

// UUID.string returns the string representation of u.
// It uses the lowercase hex-and-dash representation defined in RFC 9562.
export function (u: UUID).string() -> string {
    let (b, _) = u.marshal_text()
    return b as string
}

// UUID.marshal_text implements the [encoding.TextMarshaler] interface.
// The encoding is the same as returned by `UUID.string`
export function (u: UUID).marshal_text() -> ([byte], Error) {
    return u.append_text(([byte])::with_capacity(36))
}

// UUID.append_text implements the [encoding.TextAppender] interface.
// The encoding is the same as returned by `UUID.string`
export function (u: UUID).append_text(mutable b: [byte]) -> ([byte], Error) {
    let off = b.length()
    b = b.extend("xxxxxxxx-xxxx-xxxx-xxxx-xxxxxxxxxxxx")
    let dst = b[off..]
    hex::encode(dst[0..<8], u[0..<4])
    hex::encode(dst[9..<13], u[4..<6])
    hex::encode(dst[14..<18], u[6..<8])
    hex::encode(dst[19..<23], u[8..<10])
    hex::encode(dst[24..<36], u[10..<16])
    return (b, nil)
}

let err_invalid = errors::new("invalid uuid")

// UUID.unmarshal_text implements the [encoding.TextUnmarshaler] interface.
// The UUID is expected in a form accepted by `parse`.
export function (mutable u: &UUID).unmarshal_text(mutable b: [byte]) -> Error {
    let dst: UUID = UUID::zero()
    when b.length() is {
        "urn:uuid:".length() + 36 => {
            b = bytes::trim_prefix(b, "urn:uuid:" as [byte])
        }
        2 + 36 => {
            b = bytes::trim_prefix(b, "{" as [byte])
            b = bytes::trim_suffix(b, "}" as [byte])
        }
        32 => {
            {
                let (_, err) = hex::decode(dst[..], b)
                if err != nil {
                    return err_invalid
                }
            }
            *u = dst
            return nil
        }
    }
    if b.length() != 36 {
        return err_invalid
    }
    if b[8] != '-' or b[13] != '-' or b[18] != '-' or b[23] != '-' {
        return err_invalid
    }
    {
        let (_, err) = hex::decode(dst[0..<4], b[0..<8])
        if err != nil {
            return err_invalid
        }
    }
    {
        let (_, err) = hex::decode(dst[4..<6], b[9..<13])
        if err != nil {
            return err_invalid
        }
    }
    {
        let (_, err) = hex::decode(dst[6..<8], b[14..<18])
        if err != nil {
            return err_invalid
        }
    }
    {
        let (_, err) = hex::decode(dst[8..<10], b[19..<23])
        if err != nil {
            return err_invalid
        }
    }
    {
        let (_, err) = hex::decode(dst[10..<16], b[24..<36])
        if err != nil {
            return err_invalid
        }
    }
    *u = dst
    return nil
}

// UUID.compare compares the UUID u with v.
// If u is before v, it returns -1.
// If u is after v, it returns +1.
// If they are the same, it returns 0.
// Compare uses the big-endian byte order defined in
// [Section 6.11 of RFC 9562] for sorting.
// [Section 6.11 of RFC 9562]: https://www.rfc-editor.org/rfc/rfc9562#section-6.11
export function (u: UUID).compare(v: UUID) -> integer {
    for i in 0..<u.length() {
        {
            let c = cmp::compare(u[i], v[i])
            if c != 0 {
                return c
            }
        }
    }
    return 0
}

// new_v4 returns a new version 4 UUID.
// Version 4 UUIDs contain 122 bits of random data.
export function new_v4() -> UUID {
    let mutable u: UUID = UUID::zero()
    rand::read(u[..])
    u.set_version(4)
    u.set_variant(0b10)
    return u
}

let mutable v7mu = sync::Mutex {}

let mutable v7last_secs: uint64 = 0

let mutable v7last_timestamp: uint64 = 0

// new_v7 returns a new version 7 UUID.
// Version 7 UUIDs contain a timestamp in the most significant 48 bits,
// and at least 62 bits of random data.
// NewV7 always returns UUIDs which sort in increasing order,
// except when the system clock moves backwards.
export function new_v7() -> UUID {
    v7mu.lock()
    let now = time::now()
    let secs = now.unix() as uint64
    let nanos = now.nanosecond() as uint64
    let msecs = nanos / 1000000
    let frac = nanos - 1000000 * msecs
    let mutable timestamp = (1000 * secs + msecs) << 12
    timestamp += frac * 4096 / 1000000
    if v7last_secs > secs {
    } else if timestamp <= v7last_timestamp {
        timestamp = v7last_timestamp + 1
    }
    v7last_secs = secs
    v7last_timestamp = timestamp
    v7mu.unlock()
    let hibits = ((timestamp << 4) & 0xffff_ffff_ffff_0000) | (timestamp & 0x0ffff)
    let mutable u: UUID = UUID::zero()
    binary::big_endian.put_uint64(u[0..<8], hibits)
    rand::read(u[8..])
    u.set_version(7)
    u.set_variant(0b10)
    return u
}

function (mutable u: &UUID).set_version(version: byte) {
    u[6] = (u[6] & 0b0000_1111) | (version << 4)
}

function (mutable u: &UUID).set_variant(variant: byte) {
    u[8] = (u[8] & 0b0011_1111) | (variant << 6)
}
