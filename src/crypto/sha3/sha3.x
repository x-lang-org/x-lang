// Copyright 2024 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// Package sha3 implements the SHA-3 hash algorithms and the SHAKE extendable
// output functions defined in FIPS 202.

// Translated from go1.27.5 src/crypto/sha3/sha3.go
module sha3

import crypto
import crypto.internal.fips140.sha3
import hash
import unsafe as _

function init() {
    crypto::register_hash(crypto::SHA3_224, function() -> hash::Hash {
        return new224()
    })
    crypto::register_hash(crypto::SHA3_256, function() -> hash::Hash {
        return new256()
    })
    crypto::register_hash(crypto::SHA3_384, function() -> hash::Hash {
        return new384()
    })
    crypto::register_hash(crypto::SHA3_512, function() -> hash::Hash {
        return new512()
    })
}

//go:linkname sum224 crypto/sha3.Sum224
// sum224 returns the SHA3-224 hash of data.
export function sum224(data: [byte]) -> [byte; 28] {
    let out: [byte; 28] = ([byte; 28])::zero()
    let mutable h = sha3::new224()
    h.write(data)
    h.sum(out[..<0])
    return out
}

//go:linkname sum256 crypto/sha3.Sum256
// sum256 returns the SHA3-256 hash of data.
export function sum256(data: [byte]) -> [byte; 32] {
    let out: [byte; 32] = ([byte; 32])::zero()
    let mutable h = sha3::new256()
    h.write(data)
    h.sum(out[..<0])
    return out
}

//go:linkname sum384 crypto/sha3.Sum384
// sum384 returns the SHA3-384 hash of data.
export function sum384(data: [byte]) -> [byte; 48] {
    let out: [byte; 48] = ([byte; 48])::zero()
    let mutable h = sha3::new384()
    h.write(data)
    h.sum(out[..<0])
    return out
}

//go:linkname sum512 crypto/sha3.Sum512
// sum512 returns the SHA3-512 hash of data.
export function sum512(data: [byte]) -> [byte; 64] {
    let out: [byte; 64] = ([byte; 64])::zero()
    let mutable h = sha3::new512()
    h.write(data)
    h.sum(out[..<0])
    return out
}

//go:linkname sum_shake128 crypto/sha3.SumSHAKE128
// sum_shake128 applies the SHAKE128 extendable output function to data and
// returns an output of the given length in bytes.
export function sum_shake128(data: [byte], length: integer) -> [byte] {
    let out = ([byte])::with_length(32)
    return sum_shake128_inner(out, data, length)
}

//go:linkname sum_shake128_inner crypto/sha3.sumSHAKE128
function sum_shake128_inner(mutable out: [byte], data: [byte], length: integer) -> [byte] {
    if out.length() < length {
        out = ([byte])::with_length(length)
    } else {
        out = out[..<length]
    }
    let mutable h = sha3::new_shake128()
    h.write(data)
    h.read(out)
    return out
}

//go:linkname sum_shake256 crypto/sha3.SumSHAKE256
// sum_shake256 applies the SHAKE256 extendable output function to data and
// returns an output of the given length in bytes.
export function sum_shake256(data: [byte], length: integer) -> [byte] {
    let out = ([byte])::with_length(64)
    return sum_shake256_inner(out, data, length)
}

//go:linkname sum_shake256_inner crypto/sha3.sumSHAKE256
function sum_shake256_inner(mutable out: [byte], data: [byte], length: integer) -> [byte] {
    if out.length() < length {
        out = ([byte])::with_length(length)
    } else {
        out = out[..<length]
    }
    let mutable h = sha3::new_shake256()
    h.write(data)
    h.read(out)
    return out
}

// SHA3 is an instance of a SHA-3 hash. It implements `hash::Hash`.
// The zero value is a usable SHA3-256 hash.
export struct SHA3 {
    s: sha3::Digest,
}

//go:linkname fips140hash_sha3_unwrap crypto/internal/fips140hash.sha3Unwrap
function fips140hash_sha3_unwrap(mutable s: &SHA3) -> &sha3::Digest {
    s.init()
    return &s.s
}

//go:linkname new224 crypto/sha3.New224
// new224 creates a new SHA3-224 hash.
export function new224() -> &SHA3 {
    return &SHA3 { s: *sha3::new224() }
}

//go:linkname new256 crypto/sha3.New256
// new256 creates a new SHA3-256 hash.
export function new256() -> &SHA3 {
    return &SHA3 { s: *sha3::new256() }
}

//go:linkname new384 crypto/sha3.New384
// new384 creates a new SHA3-384 hash.
export function new384() -> &SHA3 {
    return &SHA3 { s: *sha3::new384() }
}

//go:linkname new512 crypto/sha3.New512
// new512 creates a new SHA3-512 hash.
export function new512() -> &SHA3 {
    return &SHA3 { s: *sha3::new512() }
}

function (mutable s: &SHA3).init() {
    if s.s.size() == 0 {
        *s = *new256()
    }
}

// SHA3.write absorbs more data into the hash's state.
export function (mutable s: &SHA3).write(p: [byte]) -> (integer, Error) {
    s.init()
    return s.s.write(p)
}

// SHA3.sum appends the current hash to b and returns the resulting slice.
export function (mutable s: &SHA3).sum(b: [byte]) -> [byte] {
    s.init()
    return s.s.sum(b)
}

// SHA3.reset resets the hash to its initial state.
export function (mutable s: &SHA3).reset() {
    s.init()
    s.s.reset()
}

// SHA3.size returns the number of bytes Sum will produce.
export function (mutable s: &SHA3).size() -> integer {
    s.init()
    return s.s.size()
}

// SHA3.block_size returns the hash's rate.
export function (mutable s: &SHA3).block_size() -> integer {
    s.init()
    return s.s.block_size()
}

// SHA3.marshal_binary implements [encoding.BinaryMarshaler].
export function (mutable s: &SHA3).marshal_binary() -> ([byte], Error) {
    s.init()
    return s.s.marshal_binary()
}

// SHA3.append_binary implements [encoding.BinaryAppender].
export function (mutable s: &SHA3).append_binary(p: [byte]) -> ([byte], Error) {
    s.init()
    return s.s.append_binary(p)
}

// SHA3.unmarshal_binary implements [encoding.BinaryUnmarshaler].
export function (mutable s: &SHA3).unmarshal_binary(data: [byte]) -> Error {
    s.init()
    return s.s.unmarshal_binary(data)
}

// SHA3.clone implements `hash::Cloner`.
export function (d: &SHA3).clone() -> (hash::Cloner, Error) {
    let mutable r = *d
    return (&r, nil)
}

// SHAKE is an instance of a SHAKE extendable output function.
// The zero value is a usable SHAKE256 hash.
export struct SHAKE {
    s: sha3::SHAKE,
}

function (mutable s: &SHAKE).init() {
    if s.s.size() == 0 {
        *s = *new_shake256()
    }
}

//go:linkname new_shake128 crypto/sha3.NewSHAKE128
// new_shake128 creates a new SHAKE128 XOF.
export function new_shake128() -> &SHAKE {
    return &SHAKE { s: *sha3::new_shake128() }
}

//go:linkname new_shake256 crypto/sha3.NewSHAKE256
// new_shake256 creates a new SHAKE256 XOF.
export function new_shake256() -> &SHAKE {
    return &SHAKE { s: *sha3::new_shake256() }
}

//go:linkname new_cshake128 crypto/sha3.NewCSHAKE128
// new_cshake128 creates a new cSHAKE128 XOF.
// N is used to define functions based on cSHAKE, it can be empty when plain
// cSHAKE is desired. S is a customization byte string used for domain
// separation. When N and S are both empty, this is equivalent to NewSHAKE128.
export function new_cshake128(n: [byte], s: [byte]) -> &SHAKE {
    return &SHAKE { s: *sha3::new_c_shake128(n, s) }
}

//go:linkname new_cshake256 crypto/sha3.NewCSHAKE256
// new_cshake256 creates a new cSHAKE256 XOF.
// N is used to define functions based on cSHAKE, it can be empty when plain
// cSHAKE is desired. S is a customization byte string used for domain
// separation. When N and S are both empty, this is equivalent to NewSHAKE256.
export function new_cshake256(n: [byte], s: [byte]) -> &SHAKE {
    return &SHAKE { s: *sha3::new_c_shake256(n, s) }
}

// SHAKE.write absorbs more data into the XOF's state.
// It panics if any output has already been read.
export function (mutable s: &SHAKE).write(p: [byte]) -> (integer, Error) {
    s.init()
    return s.s.write(p)
}

// SHAKE.read squeezes more output from the XOF.
// Any call to Write after a call to Read will panic.
export function (mutable s: &SHAKE).read(p: [byte]) -> (integer, Error) {
    s.init()
    return s.s.read(p)
}

// SHAKE.reset resets the XOF to its initial state.
export function (mutable s: &SHAKE).reset() {
    s.init()
    s.s.reset()
}

// SHAKE.block_size returns the rate of the XOF.
export function (mutable s: &SHAKE).block_size() -> integer {
    s.init()
    return s.s.block_size()
}

// SHAKE.marshal_binary implements [encoding.BinaryMarshaler].
export function (mutable s: &SHAKE).marshal_binary() -> ([byte], Error) {
    s.init()
    return s.s.marshal_binary()
}

// SHAKE.append_binary implements [encoding.BinaryAppender].
export function (mutable s: &SHAKE).append_binary(p: [byte]) -> ([byte], Error) {
    s.init()
    return s.s.append_binary(p)
}

// SHAKE.unmarshal_binary implements [encoding.BinaryUnmarshaler].
export function (mutable s: &SHAKE).unmarshal_binary(data: [byte]) -> Error {
    s.init()
    return s.s.unmarshal_binary(data)
}
