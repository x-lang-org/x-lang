// asmcheck
// Copyright 2023 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.1 — test/codegen/constants.x
module codegen

// A uint16 or sint16 constant shifted left.
function shifted16_bit_constants() -> [uint64; 64] {
    let mutable out: [uint64; 64] = ([uint64; 64])::zero()
    out[0] = 0x0000010008000000
    out[1] = 0xFFFFFE0004000000
    out[2] = 0xFFFF000000000000
    out[3] = 0x0FFFF00000000000
    return out
}

// A contiguous set of 1 bits, potentially wrapping.
function contiguous_mask_constants() -> [uint64; 64] {
    let mutable out: [uint64; 64] = ([uint64; 64])::zero()
    out[0] = 0xFFFFF00000000001
    out[1] = 0xFFFFF80000000001
    out[2] = 0x0FFFF80000000000
    out[3] = 0xFFFFFFFE00000001
    return out
}

function issue76449_1() -> (uint64, uint64, uint64) {
    return (0, 0, 0)
}

function issue76449_2() -> (uint64, uint64, uint64) {
    return (1, 2, 1)
}
