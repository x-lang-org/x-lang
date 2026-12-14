// asmcheck
// Copyright 2026 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.1 — test/codegen/known_bits.x
module codegen

function known_bits_phi_and(cond: boolean) -> integer {
    let mutable x = 1
    if cond {
        x = 3
    }
    return x & 1
}

function known_bits_defer_pattern(a: boolean, b: boolean) -> integer {
    let mutable bits = 0
    bits |= 1 << 0
    if a {
        bits |= 1 << 1
    }
    bits |= 1 << 2
    if b {
        bits |= 1 << 3
    }
    return bits & ((1 << 2) | (1 << 0))
}

function known_bits_xor_toggle(a: boolean, b: boolean, c: boolean) -> integer {
    let mutable bits = 0
    bits ^= 1 << 0
    if a {
        bits ^= 1 << 1
    }
    bits ^= 1 << 2
    if b {
        bits ^= 1 << 3
    }
    bits ^= 1 << 2
    if c {
        bits ^= 1 << 4
    }
    return bits & ((1 << 2) | (1 << 0))
}
