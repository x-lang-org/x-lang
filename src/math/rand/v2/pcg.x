// Copyright 2023 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/math/rand/v2/pcg.go
module rand

import errors
import internal.byteorder
import math.bits

// A PCG is a PCG generator with 128 bits of internal state.
// A zero PCG is equivalent to NewPCG(0, 0).
export struct PCG {
    hi: uint64,
    lo: uint64,
}

// new_pcg returns a new PCG seeded with the given values.
export function new_pcg(seed1: uint64, seed2: uint64) -> &PCG {
    return &PCG { hi: seed1, lo: seed2 }
}

// PCG.seed resets the PCG to behave the same way as NewPCG(seed1, seed2).
export function (mutable p: &PCG).seed(seed1: uint64, seed2: uint64) {
    p.hi = seed1
    p.lo = seed2
}

// PCG.append_binary implements the [encoding.BinaryAppender] interface.
export function (p: &PCG).append_binary(mutable b: [byte]) -> ([byte], Error) {
    b = b.extend("pcg:")
    b = byteorder::be_append_uint64(b, p.hi)
    b = byteorder::be_append_uint64(b, p.lo)
    return (b, nil)
}

// PCG.marshal_binary implements the [encoding.BinaryMarshaler] interface.
export function (mutable p: &PCG).marshal_binary() -> ([byte], Error) {
    return p.append_binary(([byte])::with_capacity(20))
}

let err_unmarshal_pcg = errors::new("invalid PCG encoding")

// PCG.unmarshal_binary implements the [encoding.BinaryUnmarshaler] interface.
export function (mutable p: &PCG).unmarshal_binary(data: [byte]) -> Error {
    if data.length() != 20 or data[..<4] as string != "pcg:" {
        return err_unmarshal_pcg
    }
    p.hi = byteorder::be_uint64(data[4..])
    p.lo = byteorder::be_uint64(data[4 + 8..])
    return nil
}

function (mutable p: &PCG).next() -> (uint64, uint64) {
    let mutable hi: uint64 = 0
    let mutable lo: uint64 = 0
    const MUL_HI = 2549297995355413924
    const MUL_LO = 4865540595714422341
    const INC_HI = 6364136223846793005
    const INC_LO = 1442695040888963407
    (hi, lo) = bits::mul64(p.lo, MUL_LO)
    hi += p.hi * MUL_LO + p.lo * MUL_HI
    let mutable c: uint64 = 0
    (lo, c) = bits::add64(lo, INC_LO, 0)
    (hi, _) = bits::add64(hi, INC_HI, c)
    p.lo = lo
    p.hi = hi
    return (hi, lo)
}

// PCG.uint64 return a uniformly-distributed random uint64 value.
export function (mutable p: &PCG).uint64() -> uint64 {
    let (mutable hi, lo) = p.next()
    // https://github.com/imneme/pcg-cpp/blob/428802d1a5/include/pcg_random.hpp#L176
    const CHEAP_MUL = 0xda942042e4dd58b5
    hi ^= hi >> 32
    hi *= CHEAP_MUL
    hi ^= hi >> 48
    hi *= lo | 1
    return hi
}
