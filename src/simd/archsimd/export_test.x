// Copyright 2025 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
//go:build goexperiment.simd && amd64
// This exposes some internal interfaces to simd_test.

// Translated from go1.27.5 src/simd/archsimd/export_test.go
module archsimd

import unsafe as _

export function (x: Int64x2).export_test_concat_selected_constant(indices: uint8, y: Int64x2) -> Int64x2 {
    return x.concat_selected_constant(indices, y)
}

export function (x: Float64x4).export_test_concat_selected_constant_grouped(indices: uint8, y: Float64x4) -> Float64x4 {
    return x.concat_selected_constant_grouped(indices, y)
}

export function (x: Float32x4).export_test_concat_selected_constant(indices: uint8, y: Float32x4) -> Float32x4 {
    return x.concat_selected_constant(indices, y)
}

export function (x: Int32x4).export_test_concat_selected_constant(indices: uint8, y: Int32x4) -> Int32x4 {
    return x.concat_selected_constant(indices, y)
}

export function (x: Uint32x8).export_test_concat_selected_constant_grouped(indices: uint8, y: Uint32x8) -> Uint32x8 {
    return x.concat_selected_constant_grouped(indices, y)
}

export function (x: Int32x8).export_test_concat_selected_constant_grouped(indices: uint8, y: Int32x8) -> Int32x8 {
    return x.concat_selected_constant_grouped(indices, y)
}

export function (x: Int32x8).export_test_tern(table: uint8, y: Int32x8, z: Int32x8) -> Int32x8 {
    return x.tern(table, y, z)
}

export function (x: Int32x4).export_test_tern(table: uint8, y: Int32x4, z: Int32x4) -> Int32x4 {
    return x.tern(table, y, z)
}

//go:linkname export_test_csc_imm4 simd/archsimd.ExportTestCscImm4
export function export_test_csc_imm4(a: uint8, b: uint8, c: uint8, d: uint8) -> uint8 {
    return cscimm4(a, b, c, d)
}

export const LLLL = LLLL_inner

export const HLLL = HLLL_inner

export const LHLL = LHLL_inner

export const HHLL = HHLL_inner

export const LLHL = LLHL_inner

export const HLHL = HLHL_inner

export const LHHL = LHHL_inner

export const HHHL = HHHL_inner

export const LLLH = LLLH_inner

export const HLLH = HLLH_inner

export const LHLH = LHLH_inner

export const HHLH = HHLH_inner

export const LLHH = LLHH_inner

export const HLHH = HLHH_inner

export const LHHH = LHHH_inner

export const HHHH = HHHH_inner
