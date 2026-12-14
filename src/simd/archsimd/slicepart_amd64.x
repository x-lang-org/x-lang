// Copyright 2025 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
//go:build goexperiment.simd && amd64

// Translated from go1.27.5 src/simd/archsimd/slicepart_amd64.go
module archsimd

import unsafe as _

//go:linkname vec_mask64 simd/archsimd.vecMask64
let vec_mask64 = ([int64; 16]) { -1, -1, -1, -1, -1, -1, -1, -1, 0, 0, 0, 0, 0, 0, 0, 0 }

//go:linkname vec_mask32 simd/archsimd.vecMask32
let vec_mask32 = ([int32; 32]) { -1, -1, -1, -1, -1, -1, -1, -1, -1, -1, -1, -1, -1, -1, -1, -1, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0 }

//go:linkname load_int8x32_part simd/archsimd.LoadInt8x32Part
// load_int8x32_part loads a Int8x32 from the slice s.
// If s has fewer than 32 elements, the remaining elements of the vector are filled with zeroes.
// If s has 32 or more elements, the function is equivalent to LoadInt8x32Slice.
export function load_int8x32_part(s: [int8]) -> (Int8x32, integer) {
    let l = s.length()
    if l >= 32 {
        return (load_int8x32(s), 32)
    }
    let x = Int8x32 {}
    if l == 0 {
        return (x, 0)
    }
    if l > 16 {
        let (v, _) = load_int8x16_part(s[16..])
        return (x.set_lo(load_int8x16(s)).set_hi(v), l)
    } else {
        let (v, _) = load_int8x16_part(s)
        return (x.set_lo(v), l)
    }
}

//go:linkname load_int16x16_part simd/archsimd.LoadInt16x16Part
// load_int16x16_part loads a Int16x16 from the slice s.
// If s has fewer than 16 elements, the remaining elements of the vector are filled with zeroes.
// If s has 16 or more elements, the function is equivalent to LoadInt16x16Slice.
export function load_int16x16_part(s: [int16]) -> (Int16x16, integer) {
    let l = s.length()
    if l >= 16 {
        return (load_int16x16(s), 16)
    }
    let x = Int16x16 {}
    if l == 0 {
        return (x, 0)
    }
    if l > 8 {
        let (v, _) = load_int16x8_part(s[8..])
        return (x.set_lo(load_int16x8(s)).set_hi(v), l)
    } else {
        let (v, _) = load_int16x8_part(s)
        return (x.set_lo(v), l)
    }
}

// Int8x32.store_part stores the elements of x into the slice s.
// It stores as many elements as will fit in s.
// If s has 32 or more elements, the method is equivalent to x.StoreSlice.
export function (x: Int8x32).store_part(s: [int8]) -> integer {
    let l = s.length()
    if l >= 32 {
        x.store(s)
        return 32
    }
    if l == 0 {
        return 0
    }
    if l > 16 {
        x.get_lo().store(s)
        x.get_hi().store_part(s[16..])
    } else {
        x.get_lo().store_part(s)
    }
    return l
}

// Int16x16.store_part stores the elements of x into the slice s.
// It stores as many elements as will fit in s.
// If s has 16 or more elements, the method is equivalent to x.StoreSlice.
export function (x: Int16x16).store_part(s: [int16]) -> integer {
    let l = s.length()
    if l >= 16 {
        x.store(s)
        return 16
    }
    if l == 0 {
        return 0
    }
    if l > 8 {
        x.get_lo().store(s)
        x.get_hi().store_part(s[8..])
    } else {
        x.get_lo().store_part(s)
    }
    return l
}
