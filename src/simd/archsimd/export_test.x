// Copyright 2025 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
//go:build goexperiment.simd && amd64
// This exposes some internal interfaces to simd_test.

// Translated from go1.27.5 src/simd/archsimd/export_test.go
module archsimd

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

export function export_test_csc_imm4(a: uint8, b: uint8, c: uint8, d: uint8) -> uint8 {
    return cscimm4(a, b, c, d)
}

export const LLLL = llll

export const HLLL = hlll

export const LHLL = lhll

export const HHLL = hhll

export const LLHL = llhl

export const HLHL = hlhl

export const LHHL = lhhl

export const HHHL = hhhl

export const LLLH = lllh

export const HLLH = hllh

export const LHLH = lhlh

export const HHLH = hhlh

export const LLHH = llhh

export const HLHH = hlhh

export const LHHH = lhhh

export const HHHH = hhhh
