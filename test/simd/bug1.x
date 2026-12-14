// compile
//x:build amd64 && goexperiment.simd
// Copyright 2025 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// Test case for ICE on picking the wrong type for the spill slot.

// X 0.0.1 — test/simd/bug1.x
module p

import simd.archsimd
import unsafe

export function f(dst: &[[[float32; 4]; 4]; 2], tos: &[[[float32; 4]; 4]; 2], blend: integer) {
    let tiny = archsimd::broadcast_float32x8(0)
    loop {
        let dst_col12 = archsimd::load_float32x8_array(dst[0][0..] as &[[float32; 4]; 2] as unsafe::Pointer as &[float32; 8])
        let dst_col34 = archsimd::load_float32x8_array(dst[0][2..] as &[[float32; 4]; 2] as unsafe::Pointer as &[float32; 8])
        let dst_col56 = archsimd::load_float32x8_array(dst[1][0..] as &[[float32; 4]; 2] as unsafe::Pointer as &[float32; 8])
        let dst_col78 = archsimd::load_float32x8_array(dst[1][2..] as &[[float32; 4]; 2] as unsafe::Pointer as &[float32; 8])
        let tos_col12 = archsimd::load_float32x8_array(tos[0][0..] as &[[float32; 4]; 2] as unsafe::Pointer as &[float32; 8])
        let tos_col34 = archsimd::load_float32x8_array(tos[0][2..] as &[[float32; 4]; 2] as unsafe::Pointer as &[float32; 8])
        let tos_col56 = archsimd::load_float32x8_array(tos[1][0..] as &[[float32; 4]; 2] as unsafe::Pointer as &[float32; 8])
        let tos_col78 = archsimd::load_float32x8_array(tos[1][2..] as &[[float32; 4]; 2] as unsafe::Pointer as &[float32; 8])
        let mutable cr0 = archsimd::Float32x8 {}
        let mutable cr1 = archsimd::Float32x8 {}
        let mutable cr2 = archsimd::Float32x8 {}
        if blend != 0 {
            let invas = tos_col78.max(tiny)
            let invad = dst_col78.max(tiny)
            let cd0 = dst_col12.mul(invad)
            let cd1 = dst_col34.mul(invad)
            let cd2 = dst_col56.mul(invad)
            let cs0 = tos_col12.mul(invas)
            let cs1 = tos_col34.mul(invas)
            let cs2 = tos_col56.mul(invas)
            let mutable cm0 = archsimd::Float32x8 {}
            let mutable cm1 = archsimd::Float32x8 {}
            let mutable cm2 = archsimd::Float32x8 {}
            when blend is {
                4 => {
                }
                10 => {
                }
                11 => {
                }
                8 => {
                }
                5 => {
                }
                1 => {
                }
                0 => {
                    cm1 = cs1
                }
                2 => {
                    cm0 = cd0.add(cs0)
                    cm1 = cd1.add(cs1)
                    cm2 = cd2.add(cs2)
                }
            }
            cr0 = dst_col78.mul(cs0).mul(cm0)
            cr1 = dst_col78.mul(cs1).mul(cm1)
            cr2 = dst_col78.mul(cs2).mul(cm2)
        }
        let mutable res_r = archsimd::Float32x8 {}
        let mutable res_g = archsimd::Float32x8 {}
        let mutable res_b = archsimd::Float32x8 {}
        let mutable res_a = archsimd::Float32x8 {}
        if blend == 0 {
            res_r = tos_col12
            res_g = tos_col34
            res_b = tos_col56
            res_a = tos_col78
        } else {
            res_r = cr0.add(dst_col12)
            res_g = cr1.add(dst_col34)
            res_b = cr2.add(dst_col56)
        }
        res_r.store_array(dst[0][0..<2] as &[[float32; 4]; 2] as unsafe::Pointer as &[float32; 8])
        res_g.store_array(dst[0][2..<4] as &[[float32; 4]; 2] as unsafe::Pointer as &[float32; 8])
        res_b.store_array(dst[1][0..<2] as &[[float32; 4]; 2] as unsafe::Pointer as &[float32; 8])
        res_a.store_array(dst[1][2..<4] as &[[float32; 4]; 2] as unsafe::Pointer as &[float32; 8])
    }
}
