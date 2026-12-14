// Copyright 2025 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
//go:build goexperiment.simd && (amd64 || arm64 || wasm)

// Translated from go1.27.5 src/simd/archsimd/string.go
module archsimd

import internal.strconv

interface Number = integer | int8 | int16 | int32 | int64 | uint | uint8 | uint16 | uint32 | uint64 | uintptr | float32 | float

function slice_to_string<T: Number>(x: [T]) -> string {
    let mutable s = ""
    let mutable pfx = "{"
    for y in x {
        s += pfx
        pfx = ","
        when y as any is {
            int8 as e => {
                s += strconv::itoa(e as integer)
            }
            int16 as e => {
                s += strconv::itoa(e as integer)
            }
            int32 as e => {
                s += strconv::itoa(e as integer)
            }
            int64 as e => {
                s += strconv::itoa(e as integer)
            }
            uint8 as e => {
                s += strconv::format_uint(e as uint64, 10)
            }
            uint16 as e => {
                s += strconv::format_uint(e as uint64, 10)
            }
            uint32 as e => {
                s += strconv::format_uint(e as uint64, 10)
            }
            uint64 as e => {
                s += strconv::format_uint(e as uint64, 10)
            }
            float32 as e => {
                s += strconv::format_float(e as float, 'g', -1, 32)
            }
            float as e => {
                s += strconv::format_float(e, 'g', -1, 64)
            }
        }
    }
    s += "}"
    return s
}
