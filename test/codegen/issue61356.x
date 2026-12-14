// asmcheck
// Copyright 2023 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// Make sure this code doesn't generate spill/restore.

// X 0.0.1 — test/codegen/issue61356.x
module codegen

function pack20(in: &[uint64; 20]) -> uint64 {
    let mutable out: uint64 = 0
    out |= 4
    out |= in[0] << 4
    out |= in[1] << 7
    out |= in[2] << 10
    out |= in[3] << 13
    out |= in[4] << 16
    out |= in[5] << 19
    out |= in[6] << 22
    out |= in[7] << 25
    out |= in[8] << 28
    out |= in[9] << 31
    out |= in[10] << 34
    out |= in[11] << 37
    out |= in[12] << 40
    out |= in[13] << 43
    out |= in[14] << 46
    out |= in[15] << 49
    out |= in[16] << 52
    out |= in[17] << 55
    out |= in[18] << 58
    out |= in[19] << 61
    return out
}
