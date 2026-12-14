// Copyright 2023 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/math/rand/v2/chacha8.go
module rand

import errors
import internal.byteorder
import internal.chacha8rand

// A ChaCha8 is a ChaCha8-based cryptographically strong
// random number generator.
export struct ChaCha8 {
    state: chacha8rand::State,
    read_buf: [byte; 8],
    read_len: integer,
}

// new_cha_cha8 returns a new ChaCha8 seeded with the given seed.
export function new_cha_cha8(seed: [byte; 32]) -> &ChaCha8 {
    let mutable c = &ChaCha8 {}
    c.state.init(seed)
    return c
}

// ChaCha8.seed resets the ChaCha8 to behave the same way as NewChaCha8(seed).
export function (mutable c: &ChaCha8).seed(seed: [byte; 32]) {
    c.state.init(seed)
    c.read_len = 0
    c.read_buf = ([byte; 8])::zero()
}

// ChaCha8.uint64 returns a uniformly distributed random uint64 value.
export function (mutable c: &ChaCha8).uint64() -> uint64 {
    loop {
        let (x, ok) = c.state.next()
        if ok {
            return x
        }
        c.state.refill()
    }
}

// ChaCha8.read reads exactly p.length() bytes into p.
// It always returns p.length() and a nil error.
// If calls to Read and Uint64 are interleaved, the order in which bits are
// returned by the two is undefined, and Read may return bits generated before
// the last call to Uint64.
export function (mutable c: &ChaCha8).read(mutable p: [byte]) -> (integer, Error) {
    let mutable n: integer = 0
    let err: Error = nil
    if c.read_len > 0 {
        n = p.copy_from(c.read_buf[c.read_buf.length() - c.read_len..])
        c.read_len -= n
        p = p[n..]
    }
    while p.length() >= 8 {
        byteorder::le_put_uint64(p, c.uint64())
        p = p[8..]
        n += 8
    }
    if p.length() > 0 {
        byteorder::le_put_uint64(c.read_buf[..], c.uint64())
        n += p.copy_from(c.read_buf[..])
        c.read_len = 8 - p.length()
    }
    return (n, err)
}

// ChaCha8.unmarshal_binary implements the [encoding.BinaryUnmarshaler] interface.
export function (mutable c: &ChaCha8).unmarshal_binary(mutable data: [byte]) -> Error {
    let mutable ok: boolean = false
    (data, ok) = cut_prefix(data, "readbuf:" as [byte])
    if ok {
        let mutable buf: [byte] = nil
        (buf, data, ok) = read_uint8_length_prefixed(data)
        if not ok {
            return errors::new("invalid ChaCha8 Read buffer encoding")
        }
        c.read_len = c.read_buf[c.read_buf.length() - buf.length()..].copy_from(buf)
    }
    return chacha8rand::unmarshal(&c.state, data)
}

function cut_prefix(s: [byte], prefix: [byte]) -> ([byte], boolean) {
    if s.length() < prefix.length() or s[..<prefix.length()] as string != prefix as string {
        return (s, false)
    }
    return (s[prefix.length()..], true)
}

function read_uint8_length_prefixed(b: [byte]) -> ([byte], [byte], boolean) {
    if b.length() == 0 or b.length() < (1 + b[0]) as integer {
        return (nil, nil, false)
    }
    return (b[1..<1 + b[0]], b[1 + b[0]..], true)
}

// ChaCha8.append_binary implements the [encoding.BinaryAppender] interface.
export function (mutable c: &ChaCha8).append_binary(mutable b: [byte]) -> ([byte], Error) {
    if c.read_len > 0 {
        b = b.extend("readbuf:")
        b = b.appending(c.read_len as uint8)
        b = b.extend(c.read_buf[c.read_buf.length() - c.read_len..])
    }
    return (b.extend(chacha8rand::marshal(&c.state)), nil)
}

// ChaCha8.marshal_binary implements the [encoding.BinaryMarshaler] interface.
export function (mutable c: &ChaCha8).marshal_binary() -> ([byte], Error) {
    return c.append_binary(([byte])::with_capacity(64))
}
