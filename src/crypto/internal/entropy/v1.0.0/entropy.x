// Copyright 2025 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// Package entropy implements a CPU jitter-based SP 800-90B entropy source.

// Translated from go1.27.5 src/crypto/internal/entropy/v1.0.0/entropy.go
module entropy

import crypto.internal.fips140deps.time
import errors
import sync.atomic
import unsafe

// version returns the version of the entropy source.
// This is independent of the FIPS 140-3 module version, in order to reuse the
// ESV certificate across module versions.
export function version() -> string {
    return "v1.0.0"
}

// ScratchBuffer is a large buffer that will be written to using atomics, to
// generate noise from memory access timings. Its contents do not matter.
export type ScratchBuffer = [byte; 1 << 25]

// seed returns a 384-bit seed with full entropy.
// memory is passed in to allow changing the allocation strategy without
// modifying the frozen and certified entropy source in this package.
// Seed returns an error if the entropy source startup health tests fail, which
// has a non-negligible chance of happening.
export function seed(memory: &ScratchBuffer) -> ([byte; 48], Error) {
    let mutable samples_1: [byte; 1024] = ([byte; 1024])::zero()
    {
        let err = samples(samples_1[..], memory)
        if err != nil {
            return (([byte; 48])::zero(), err)
        }
    }
    return (sha384(&samples_1), nil)
}

// samples starts a new entropy source, collects the requested number of
// samples, conducts startup health tests, and returns the samples or an error
// if the health tests fail.
// The health tests have a non-negligible chance of failing.
export function samples(mutable samples: [uint8], memory: &ScratchBuffer) -> Error {
    if samples.length() < 1024 {
        return errors::new("entropy: at least 1024 samples are required for startup health tests")
    }
    let mutable s = new_source(memory)
    for _ in 0..<4 {
        _ = s.sample()
    }
    for i in 0..<samples.length() {
        samples[i] = s.sample()
    }
    {
        let err = repetition_count_test(samples)
        if err != nil {
            return err
        }
    }
    {
        let err = adaptive_proportion_test(samples)
        if err != nil {
            return err
        }
    }
    return nil
}

struct Source {
    memory: &ScratchBuffer,
    lcg_state: uint32,
    previous: int64,
}

function new_source(memory: &ScratchBuffer) -> &Source {
    return &Source { memory: memory, lcg_state: time::high_precision_now() as uint32, previous: time::high_precision_now() }
}

// touch_memory performs a write to memory at the given index.
// The memory slice is passed in and may be shared across sources e.g. to avoid
// the significant (~500µs) cost of zeroing a new allocation on every `seed` call.
function touch_memory(mutable memory: &ScratchBuffer, mutable idx: uint32) {
    idx = idx / 4 * 4
    let u32 = (&memory[idx]) as unsafe::Pointer as &uint32
    let last = atomic::load_uint32(u32)
    atomic::swap_uint32(u32, last + 13)
}

export function (mutable s: &Source).sample() -> uint8 {
    let memory = s.memory
    let mutable lcg_state = s.lcg_state
    if memory == nil {
        panic("entropy: nil memory buffer")
    }
    for _ in 0..<64 {
        lcg_state = 1664525 * lcg_state + 1013904223
        let idx = (lcg_state >> 6) & ((1 << 25) - 1)
        touch_memory(memory, idx)
    }
    s.lcg_state = lcg_state
    let t = time::high_precision_now()
    let sample = t - s.previous
    s.previous = t
    return sample as uint8
}

// repetition_count_test implements the repetition count test from SP 800-90B
// Section 4.4.1. It returns an error if any symbol is repeated C = 41 or more
// times in a row.
// This C value is calculated from a target failure probability α = 2⁻²⁰ and a
// claimed min-entropy per symbol h = 0.5 bits, using the formula in SP 800-90B
// Section 4.4.1.
// sage: α = 2^-20
// sage: H = 0.5
// sage: 1 + ceil(-log(α, 2) / H)
// 41
export function repetition_count_test(samples: [uint8]) -> Error {
    let mutable x = samples[0]
    let mutable count = 1
    for y in samples[1..] {
        if y == x {
            count += 1
            if count >= 41 {
                return errors::new("entropy: repetition count health test failed")
            }
        } else {
            x = y
            count = 1
        }
    }
    return nil
}

// adaptive_proportion_test implements the adaptive proportion test from SP 800-90B
// Section 4.4.2. It returns an error if any symbol appears C = 410 or more
// times in the last W = 512 samples.
// This C value is calculated from a target failure probability α = 2⁻²⁰, a
// window size W = 512, and a claimed min-entropy per symbol h = 0.5 bits, using
// the formula in SP 800-90B Section 4.4.2, equivalent to the Microsoft Excel
// formula 1+CRITBINOM(W, power(2,(−H)),1−α).
// sage: from scipy.stats import binom
// sage: α = 2^-20
// sage: H = 0.5
// sage: W = 512
// sage: C = 1 + binom.ppf(1 - α, W, 2**(-H))
// sage: ceil(C)
// 410
export function adaptive_proportion_test(samples: [uint8]) -> Error {
    let mutable counts: [integer; 256] = ([integer; 256])::zero()
    for (i, x) in samples {
        counts[x] += 1
        if i >= 512 {
            counts[samples[i - 512]] -= 1
        }
        if counts[x] >= 410 {
            return errors::new("entropy: adaptive proportion health test failed")
        }
    }
    return nil
}
