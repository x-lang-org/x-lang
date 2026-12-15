// Copyright 2023 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// Package chacha8rand implements a pseudorandom generator
// based on ChaCha8. It is used by both runtime and math/rand/v2
// and must have minimal dependencies.

// X 0.0.2 — src/internal/chacha8rand/chacha8.x
module chacha8rand

import internal.byteorder
import internal.cpu
import unsafe

const OFFSET_LOONG64_HAS_LSX = unsafe::offsetof(cpu::loong64.has_lsx)

const OFFSET_RISCV64_HAS_V = unsafe::offsetof(cpu::riscv64.has_v)

const CTR_INC = 4

const CTR_MAX = 16

const CHUNK = 32

const RESEED = 4

//x:linkname block_inner internal/chacha8rand.block
// block_inner is the chacha8rand block function.
extern function block_inner(seed: &[uint64; 4], blocks: &[uint64; 32], counter: uint32)

// A State holds the state for a single random generator.
// It must be used from one task at a time.
// If used by multiple tasks at a time, the tasks
// may see the same random values, but the code will not
// crash or cause out-of-bounds memory accesses.
export struct State {
    buf: [uint64; 32],
    seed: [uint64; 4],
    i: uint32,
    n: uint32,
    c: uint32,
}

// State.next returns the next random value, along with a boolean
// indicating whether one was available.
// If one is not available, the caller should call Refill
// and then repeat the call to Next.
// Next is //go:nosplit to allow its use in the runtime
// with per-m data without holding the per-m lock.
//x:nosplit
export function (mutable s: &State).next() -> (uint64, boolean) {
    let i = s.i
    if i >= s.n {
        return (0, false)
    }
    s.i = i + 1
    return (s.buf[i & 31], true)
}

// State.init seeds the State with the given seed value.
export function (mutable s: &State).init(seed: [byte; 32]) {
    s.init64(([uint64; 4]) { byteorder::le_uint64(seed[0 * 8..]), byteorder::le_uint64(seed[1 * 8..]), byteorder::le_uint64(seed[2 * 8..]), byteorder::le_uint64(seed[3 * 8..]) })
}

// State.init64 seeds the state with the given seed value.
export function (mutable s: &State).init64(seed: [uint64; 4]) {
    s.seed = seed
    block_inner(&s.seed, &s.buf, 0)
    s.c = 0
    s.i = 0
    s.n = CHUNK
}

// State.refill refills the state with more random values.
// After a call to Refill, an immediate call to Next will succeed
// (unless multiple tasks are incorrectly sharing a state).
export function (mutable s: &State).refill() {
    s.c += CTR_INC
    if s.c == CTR_MAX {
        s.seed[0] = s.buf[s.buf.length() - RESEED + 0]
        s.seed[1] = s.buf[s.buf.length() - RESEED + 1]
        s.seed[2] = s.buf[s.buf.length() - RESEED + 2]
        s.seed[3] = s.buf[s.buf.length() - RESEED + 3]
        s.c = 0
    }
    block_inner(&s.seed, &s.buf, s.c)
    s.i = 0
    s.n = s.buf.length() as uint32
    if s.c == CTR_MAX - CTR_INC {
        s.n = (s.buf.length() as uint32) - RESEED
    }
}

// State.reseed reseeds the state with new random values.
// After a call to Reseed, any previously returned random values
// have been erased from the memory of the state and cannot be
// recovered.
export function (mutable s: &State).reseed() {
    let mutable seed: [uint64; 4] = ([uint64; 4])::zero()
    for i in 0..<seed.length() {
        loop {
            let (x, ok) = s.next()
            if ok {
                seed[i] = x
                break
            }
            s.refill()
        }
    }
    s.init64(seed)
}

//x:linkname marshal internal/chacha8rand.Marshal
// marshal marshals the state into a byte slice.
// Marshal and Unmarshal are functions, not methods,
// so that they will not be linked into the runtime
// when it uses the State struct, since the runtime
// does not need these.
export function marshal(s: &State) -> [byte] {
    let data = ([byte])::with_length(6 * 8)
    data.copy_from("chacha8:")
    let used = s.c / CTR_INC * CHUNK + s.i
    byteorder::be_put_uint64(data[1 * 8..], used as uint64)
    for (i, seed) in s.seed {
        byteorder::le_put_uint64(data[(2 + i) * 8..], seed)
    }
    return data
}

struct ErrUnmarshalChaCha8 {}

export function (&ErrUnmarshalChaCha8).error() -> string {
    return "invalid ChaCha8 encoding"
}

//x:linkname unmarshal internal/chacha8rand.Unmarshal
// unmarshal unmarshals the state from a byte slice.
export function unmarshal(mutable s: &State, data: [byte]) -> Error {
    if data.length() != 6 * 8 or data[..<8] as string != "chacha8:" {
        return &ErrUnmarshalChaCha8 {}
    }
    let used = byteorder::be_uint64(data[1 * 8..])
    if used > CTR_MAX / CTR_INC * CHUNK - RESEED {
        return &ErrUnmarshalChaCha8 {}
    }
    for i in 0..<s.seed.length() {
        s.seed[i] = byteorder::le_uint64(data[(2 + i) * 8..])
    }
    s.c = CTR_INC * ((used as uint32) / CHUNK)
    block_inner(&s.seed, &s.buf, s.c)
    s.i = (used as uint32) % CHUNK
    s.n = CHUNK
    if s.c == CTR_MAX - CTR_INC {
        s.n = CHUNK - RESEED
    }
    return nil
}
