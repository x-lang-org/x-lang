// Copyright 2014 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// Package sha3 implements the SHA-3 fixed-output-length hash functions and
// the SHAKE variable-output-length functions defined by [FIPS 202], as well as
// the cSHAKE extendable-output-length functions defined by [SP 800-185].
//
// [FIPS 202]: https://doi.org/10.6028/NIST.FIPS.202
// [SP 800-185]: https://doi.org/10.6028/NIST.SP.800-185

// Translated from go1.27.5 src/crypto/internal/fips140/sha3/sha3.go
module sha3

import crypto.internal.fips140
import crypto.internal.fips140.subtle
import errors

// SpongeDirection indicates the direction bytes are flowing through the sponge.
type SpongeDirection = integer

// SPONGE_ABSORBING indicates that the sponge is absorbing input.
const SPONGE_ABSORBING: SpongeDirection = 0

// SPONGE_SQUEEZING indicates that the sponge is being squeezed.
const SPONGE_SQUEEZING: SpongeDirection = 1

export struct Digest {
    a: [byte; 1600 / 8],
    n: integer,
    rate: integer,
    dsbyte: byte,
    output_len: integer,
    state: SpongeDirection,
}

// Digest.block_size returns the rate of sponge underlying this hash function.
export function (d: &Digest).block_size() -> integer {
    return d.rate
}

// Digest.size returns the output size of the hash function in bytes.
export function (d: &Digest).size() -> integer {
    return d.output_len
}

// Digest.reset resets the Digest to its initial state.
export function (mutable d: &Digest).reset() {
    d.a[..].clear()
    d.state = SPONGE_ABSORBING
    d.n = 0
}

export function (d: &Digest).clone() -> &Digest {
    let mutable ret = *d
    return &ret
}

// Digest.permute applies the KeccakF-1600 permutation.
function (mutable d: &Digest).permute() {
    keccak_f1600(&d.a)
    d.n = 0
}

// Digest.pad_and_permute appends the domain separation bits in dsbyte, applies
// the multi-bitrate 10..1 padding rule, and permutes the state.
function (mutable d: &Digest).pad_and_permute() {
    d.a[d.n] ^= d.dsbyte
    d.a[d.rate - 1] ^= 0x80
    d.permute()
    d.state = SPONGE_SQUEEZING
}

// Digest.write absorbs more data into the hash's state.
export function (mutable d: &Digest).write(p: [byte]) -> (integer, Error) {
    return d.write_inner(p)
}

function (mutable d: &Digest).write_generic(mutable p: [byte]) -> (integer, Error) {
    let mutable n: integer = 0
    let err: Error = nil
    if d.state != SPONGE_ABSORBING {
        panic("sha3: Write after Read")
    }
    n = p.length()
    while p.length() > 0 {
        let x = subtle::xor_bytes(d.a[d.n..<d.rate], d.a[d.n..<d.rate], p)
        d.n += x
        p = p[x..]
        if d.n == d.rate {
            d.permute()
        }
    }
    return (n, err)
}

// read squeezes an arbitrary number of bytes from the sponge.
function (mutable d: &Digest).read_generic(mutable out: [byte]) -> (integer, Error) {
    let mutable n: integer = 0
    let err: Error = nil
    if d.state == SPONGE_ABSORBING {
        d.pad_and_permute()
    }
    n = out.length()
    while out.length() > 0 {
        if d.n == d.rate {
            d.permute()
        }
        let x = out.copy_from(d.a[d.n..<d.rate])
        d.n += x
        out = out[x..]
    }
    return (n, err)
}

// Digest.sum appends the current hash to b and returns the resulting slice.
// It does not change the underlying hash state.
export function (mutable d: &Digest).sum(b: [byte]) -> [byte] {
    if d.dsbyte == DSBYTE_KECCAK {
        fips140::record_non_approved()
    } else {
        fips140::record_approved()
    }
    return d.sum_inner(b)
}

function (mutable d: &Digest).sum_generic(b: [byte]) -> [byte] {
    if d.state != SPONGE_ABSORBING {
        panic("sha3: Sum after Read")
    }
    let mutable dup = d.clone()
    let hash = ([byte])::with_length_and_capacity(dup.output_len, 64)
    dup.read(hash)
    return b.extend(hash)
}

const MAGIC_SHA3 = "sha\x08"

const MAGIC_SHAKE = "sha\x09"

const MAGIC_C_SHAKE = "sha\x0a"

const MAGIC_KECCAK = "sha\x0b"

// magic || rate || main state || n || sponge direction
const MARSHALED_SIZE = MAGIC_SHA3.length() + 1 + 200 + 1 + 1

export function (mutable d: &Digest).marshal_binary() -> ([byte], Error) {
    return d.append_binary(([byte])::with_capacity(MARSHALED_SIZE))
}

export function (d: &Digest).append_binary(mutable b: [byte]) -> ([byte], Error) {
    when d.dsbyte is {
        DSBYTE_SHA3 => {
            b = b.extend(MAGIC_SHA3)
        }
        DSBYTE_SHAKE => {
            b = b.extend(MAGIC_SHAKE)
        }
        DSBYTE_C_SHAKE => {
            b = b.extend(MAGIC_C_SHAKE)
        }
        DSBYTE_KECCAK => {
            b = b.extend(MAGIC_KECCAK)
        }
        _ => {
            panic("unknown dsbyte")
        }
    }
    b = b.appending(d.rate as byte)
    b = b.extend(d.a[..])
    b = b.appending_all([d.n as byte, d.state as byte])
    return (b, nil)
}

export function (mutable d: &Digest).unmarshal_binary(mutable b: [byte]) -> Error {
    if b.length() != MARSHALED_SIZE {
        return errors::new("sha3: invalid hash state")
    }
    let magic = b[..<MAGIC_SHA3.length()] as string
    b = b[MAGIC_SHA3.length()..]
    when {
        magic == MAGIC_SHA3 and d.dsbyte == DSBYTE_SHA3 => {
        }
        magic == MAGIC_SHAKE and d.dsbyte == DSBYTE_SHAKE => {
        }
        magic == MAGIC_C_SHAKE and d.dsbyte == DSBYTE_C_SHAKE => {
        }
        magic == MAGIC_KECCAK and d.dsbyte == DSBYTE_KECCAK => {
        }
        _ => {
            return errors::new("sha3: invalid hash state identifier")
        }
    }
    let rate = b[0] as integer
    b = b[1..]
    if rate != d.rate {
        return errors::new("sha3: invalid hash state function")
    }
    d.a[..].copy_from(b)
    b = b[d.a.length()..]
    let n = b[0] as integer
    let state = b[1] as SpongeDirection
    if n > d.rate {
        return errors::new("sha3: invalid hash state")
    }
    d.n = n
    if state != SPONGE_ABSORBING and state != SPONGE_SQUEEZING {
        return errors::new("sha3: invalid hash state")
    }
    d.state = state
    return nil
}
