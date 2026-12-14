// run
// Copyright 2024 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.1 — test/fixedbugs/issue68227.x
module main

import fmt

type SomeType = [uint64]

function (mutable s: &SomeType).push(v: uint64) {
    *s = (*s).appending(v)
}

function (mutable s: &SomeType).problematic_fn(x1_lo: uint64, x1_hi: uint64, x2_lo: uint64, x2_hi: uint64) {
    let r1 = ((x1_lo >> 0) as int16 as int32) * ((x2_lo >> 0) as int16 as int32)
    g()
    let r3 = ((x1_lo >> 32) as int16 as int32) * ((x2_lo >> 32) as int16 as int32)
    let r4 = ((x1_lo >> 48) as int16 as int32) * ((x2_lo >> 48) as int16 as int32)
    let r5 = ((x1_hi >> 0) as int16 as int32) * ((x2_hi >> 0) as int16 as int32)
    let r7 = ((x1_hi >> 32) as int16 as int32) * ((x2_hi >> 32) as int16 as int32)
    let r8 = ((x1_hi >> 48) as int16 as int32) * ((x2_hi >> 48) as int16 as int32)
    s.push((r1 as uint32 as uint64) | (((r3 + r4) as uint32 as uint64) << 32))
    s.push((r5 as uint32 as uint64) | (((r7 + r8) as uint32 as uint64) << 32))
}

//x:noinline
function g() {
}

function main() {
    let mutable s = &(nil as SomeType)
    s.problematic_fn(0x1000100010001, 0x1000100010001, 0xffffffffffffffff, 0xffffffffffffffff)
    {
        let mutable i = 0
        while i < 2 {
            {
                let got = (*s)[i]
                let want = 0xfffffffeffffffff as uint64
                if got != want {
                    fmt::printf("s[%d]=%x, want %x\n", i, got, want)
                }
            }
            i += 1
        }
    }
}
