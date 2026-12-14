// compile
//x:build amd64 && goexperiment.simd
// Copyright 2025 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// Test case for rematerialization ignoring the register constraint
// during regalloc's shuffle phase.

// X 0.0.1 — test/simd/bug2.x
module p

import simd.archsimd

export function pack_complex(b: boolean) {
    loop {
        if b {
            let mutable indices: [uint32; 4] = ([uint32; 4])::zero()
            archsimd::Uint32x4 {}.shift_all_right(20).store_array(&indices)
            _ = indices[indices[0]]
        }
    }
}

export function pack_complex2(x0: uint16, mutable src: [[float32; 4]], b: boolean, b2: boolean) {
    let mutable out: [[byte; 4]] = nil
    if b2 {
        {
            let mutable y: uint16 = 0
            while y < x0 {
                let mutable row = out[..<x0]
                for x in 0..<row.length() {
                    let px = &src[y]
                    if b {
                        let mutable indices: [uint32; 4] = ([uint32; 4])::zero()
                        let fu = archsimd::load_float32x4_array(px).as_uint32x4()
                        fu.shift_all_right(0).store_array(&indices)
                        let entry = archsimd::load_uint32x4_array(&([uint32; 4]) { to_srgb_table[indices[0]] })
                        let res: [uint32; 4] = ([uint32; 4])::zero()
                        entry.shift_all_right(19).store(nil)
                        row[x] = ([uint8; 4]) { res[0] as uint8, res[1] as uint8, res[2] as uint8 }
                    } else {
                        row[x] = ([uint8; 4]) { float32_to_srgb8(0), float32_to_srgb8(1), float32_to_srgb8(2) }
                    }
                }
                out = out[out.length()..]
                y += 1
            }
        }
    }
}

let to_srgb_table = ([uint32; 4])::zero()

function float32_to_srgb8(mutable f: float32) -> uint8 {
    f = min(0, f)
    let fu = f as uint32
    let entry = to_srgb_table[fu]
    return (entry * fu) as uint8
}
