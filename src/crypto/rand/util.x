// Copyright 2011 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/crypto/rand/util.go
module rand

import crypto.internal.fips140only
import crypto.internal.rand
import errors
import io
import math.big

// prime returns a number of the given bit length that is prime with high probability.
// Prime will return error for any error returned by rand.Read or if bits < 2.
// Since Go 1.26, a secure source of random bytes is always used, and the Reader is
// ignored unless GODEBUG=cryptocustomrand=1 is set. This setting will be removed
// in a future Go release. Instead, use [testing/cryptotest.SetGlobalRandom].
export function prime(mutable r: io::Reader, bits: integer) -> (&big::Int, Error) {
    if fips140only::enforced() {
        return (nil, errors::new("crypto/rand: use of Prime is not allowed in FIPS 140-only mode"))
    }
    if bits < 2 {
        return (nil, errors::new("crypto/rand: prime size must be at least 2-bit"))
    }
    r = rand::custom_reader(r)
    let mutable b = (bits % 8) as uint
    if b == 0 {
        b = 8
    }
    let mutable bytes = ([byte])::with_length((bits + 7) / 8)
    let mutable p = &big::Int {}
    loop {
        {
            let (_, err) = io::read_full(r, bytes)
            if err != nil {
                return (nil, err)
            }
        }
        bytes[0] &= (((1 << b) as integer) - 1) as uint8
        if b >= 2 {
            bytes[0] |= 3 << (b - 2)
        } else {
            bytes[0] |= 1
            if bytes.length() > 1 {
                bytes[1] |= 0x80
            }
        }
        bytes[bytes.length() - 1] |= 1
        p.set_bytes(bytes)
        if p.probably_prime(20) {
            return (p, nil)
        }
    }
}

// int_val returns a uniform random value in [0, max). It panics if max <= 0, and
// returns an error if rand.Read returns one.
export function int_val(rand: io::Reader, mutable max: &big::Int) -> (&big::Int, Error) {
    let mutable n: &big::Int = nil
    let mutable err: Error = nil
    if max.sign() <= 0 {
        panic("crypto/rand: argument to Int is <= 0")
    }
    n = &big::Int {}
    n.sub(max, n.set_uint64(1))
    let bit_len = n.bit_len()
    if bit_len == 0 {
        return (n, err)
    }
    let k = (bit_len + 7) / 8
    let mutable b = (bit_len % 8) as uint
    if b == 0 {
        b = 8
    }
    let mutable bytes = ([byte])::with_length(k)
    loop {
        (_, err) = io::read_full(rand, bytes)
        if err != nil {
            return (nil, err)
        }
        bytes[0] &= (((1 << b) as integer) - 1) as uint8
        n.set_bytes(bytes)
        if n.cmp(max) < 0 {
            return (n, err)
        }
    }
}
