// asmcheck
// Copyright 2023 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.1 — test/codegen/memops_bigoffset.x
module codegen

struct Big1 {
    w: [uint32; 1 << 30 - 1],
}

struct Big2 {
    d: [uint64; 1 << 29 - 1],
}

function load_large_offset(sw: &Big1, sd: &Big2) -> (uint32, uint64) {
    let a3 = sw.w[1 << 10]
    let b3 = sw.w[1 << 16]
    let c3 = sw.w[1 << 28]
    let d3 = sw.w[1 << 29]
    let a4 = sd.d[1 << 10]
    let b4 = sd.d[1 << 16]
    let c4 = sd.d[1 << 27]
    let d4 = sd.d[1 << 28]
    return (a3 + b3 + c3 + d3, a4 + b4 + c4 + d4)
}

function store_large_offset(mutable sw: &Big1, mutable sd: &Big2) {
    sw.w[1 << 10] = 10 as uint32
    sw.w[1 << 16] = 20 as uint32
    sw.w[1 << 28] = 30 as uint32
    sw.w[1 << 29] = 40 as uint32
    sd.d[1 << 10] = 40 as uint64
    sd.d[1 << 16] = 50 as uint64
    sd.d[1 << 27] = 60 as uint64
    sd.d[1 << 28] = 70 as uint64
}
