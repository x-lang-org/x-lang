// Copyright 2026 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
//go:build goexperiment.simd && arm64

// Translated from go1.27.5 src/simd/archsimd/slicepart_arm64.go
module archsimd

import unsafe

//go:linkname load_uint32x4_part simd/archsimd.LoadUint32x4Part
// load_uint32x4_part loads a Int32x4 from the slice s.
// If s has fewer than 4 elements, the remaining elements of the vector are filled with zeroes.
// If s has 4 or more elements, the function is equivalent to LoadUint32x4.
export function load_uint32x4_part(mutable s: [uint32]) -> (Uint32x4, integer) {
    let l = s.length()
    if l >= 4 {
        return (load_uint32x4(s), 4)
    }
    let mutable x = Uint32x4 {}
    if l == 0 {
        return (x, 0)
    }
    if l >= 2 {
        x = x.reshape_to_uint64s().set_elem(0, *uint64at_p32(&s[0])).reshape_to_uint32s()
        if l == 3 {
            x = x.set_elem(2, s[2])
        }
    } else {
        x = x.set_elem(0, s[0])
    }
    return (x, l)
}

// Uint32x4.store_part stores the elements of x into the slice s.
// It stores as many elements as will fit in s.
// If s has 4 or more elements, the method is equivalent to x.Store.
export function (x: Uint32x4).store_part(mutable s: [uint32]) -> integer {
    let l = s.length()
    if l >= 4 {
        x.store(s)
        return 4
    }
    if l == 0 {
        return 0
    }
    if l >= 2 {
        *uint64at_p32(&s[0]) = x.reshape_to_uint64s().get_elem(0)
        if l == 3 {
            s[2] = x.get_elem(2)
        }
    } else {
        s[0] = x.get_elem(0)
    }
    return l
}

//go:linkname load_uint64x2_part simd/archsimd.LoadUint64x2Part
// load_uint64x2_part loads a Int64x2 from the slice s.
// If s has fewer than 2 elements, the remaining elements of the vector are filled with zeroes.
// If s has 2 or more elements, the function is equivalent to LoadUint64x2.
export function load_uint64x2_part(s: [uint64]) -> (Uint64x2, integer) {
    let l = s.length()
    if l >= 2 {
        return (load_uint64x2(s), 2)
    }
    let mutable x = Uint64x2 {}
    if l == 0 {
        return (x, 0)
    }
    x = x.set_elem(0, s[0])
    return (x, 1)
}

// Uint64x2.store_part stores the elements of x into the slice s.
// It stores as many elements as will fit in s.
// If s has 2 or more elements, the method is equivalent to x.Store.
export function (x: Uint64x2).store_part(mutable s: [uint64]) -> integer {
    let l = s.length()
    if l >= 2 {
        x.store(s)
        return 2
    }
    if l == 0 {
        return 0
    }
    s[0] = x.get_elem(0)
    return 1
}

//go:linkname load_int32x4_part simd/archsimd.LoadInt32x4Part
// load_int32x4_part loads a Int32x4 from the slice s.
// If s has fewer than 4 elements, the remaining elements of the vector are filled with zeroes.
// If s has 4 or more elements, the function is equivalent to LoadInt32x4.
export function load_int32x4_part(mutable s: [int32]) -> (Int32x4, integer) {
    if s.length() == 0 {
        let zero = Int32x4 {}
        return (zero, 0)
    }
    let t = unsafe::slice((&s[0]) as unsafe::Pointer as &uint32, s.length())
    let (v, l) = load_uint32x4_part(t)
    return (v.bits_to_int32(), l)
}

// Int32x4.store_part stores the 4 elements of x into the slice s.
// It stores as many elements as will fit in s.
// If s has 4 or more elements, the method is equivalent to x.Store.
export function (x: Int32x4).store_part(mutable s: [int32]) -> integer {
    if s.length() == 0 {
        return 0
    }
    let t = unsafe::slice((&s[0]) as unsafe::Pointer as &uint32, s.length())
    return x.to_bits().store_part(t)
}

//go:linkname load_int64x2_part simd/archsimd.LoadInt64x2Part
// load_int64x2_part loads a Int64x2 from the slice s.
// If s has fewer than 2 elements, the remaining elements of the vector are filled with zeroes.
// If s has 2 or more elements, the function is equivalent to LoadInt64x2.
export function load_int64x2_part(mutable s: [int64]) -> (Int64x2, integer) {
    if s.length() == 0 {
        let zero = Int64x2 {}
        return (zero, 0)
    }
    let t = unsafe::slice((&s[0]) as unsafe::Pointer as &uint64, s.length())
    let (v, l) = load_uint64x2_part(t)
    return (v.bits_to_int64(), l)
}

// Int64x2.store_part stores the 2 elements of x into the slice s.
// It stores as many elements as will fit in s.
// If s has 2 or more elements, the method is equivalent to x.Store.
export function (x: Int64x2).store_part(mutable s: [int64]) -> integer {
    if s.length() == 0 {
        return 0
    }
    let t = unsafe::slice((&s[0]) as unsafe::Pointer as &uint64, s.length())
    return x.to_bits().store_part(t)
}

//go:linkname load_float32x4_part simd/archsimd.LoadFloat32x4Part
// load_float32x4_part loads a Float32x4 from the slice s.
// If s has fewer than 4 elements, the remaining elements of the vector are filled with zeroes.
// If s has 4 or more elements, the function is equivalent to LoadFloat32x4.
export function load_float32x4_part(mutable s: [float32]) -> (Float32x4, integer) {
    let l = s.length()
    if l >= 4 {
        return (load_float32x4(s), 4)
    }
    let mutable x = Float32x4 {}
    if l == 0 {
        return (x, l)
    }
    if l >= 2 {
        x = x.to_bits().reshape_to_uint64s().bits_to_float64().set_elem(0, *float64at_p32(&s[0])).to_bits().reshape_to_uint32s().bits_to_float32()
        if l == 3 {
            x = x.set_elem(2, s[2])
        }
    } else {
        x = x.set_elem(0, s[0])
    }
    return (x, l)
}

// Float32x4.store_part stores the elements of x into the slice s.
// It stores as many elements as will fit in s.
// If s has 4 or more elements, the method is equivalent to x.Store.
export function (x: Float32x4).store_part(mutable s: [float32]) -> integer {
    let l = s.length()
    if l >= 4 {
        x.store(s)
        return 4
    }
    if l == 0 {
        return 0
    }
    if l >= 2 {
        *float64at_p32(&s[0]) = x.to_bits().reshape_to_uint64s().bits_to_float64().get_elem(0)
        if l == 3 {
            s[2] = x.get_elem(2)
        }
    } else {
        s[0] = x.get_elem(0)
    }
    return l
}

//go:linkname load_float64x2_part simd/archsimd.LoadFloat64x2Part
// load_float64x2_part loads a Float64x2 from the slice s.
// If s has fewer than 2 elements, the remaining elements of the vector are filled with zeroes.
// If s has 2 or more elements, the function is equivalent to LoadFloat64x2.
export function load_float64x2_part(s: [float]) -> (Float64x2, integer) {
    let l = s.length()
    if l >= 2 {
        return (load_float64x2(s), 2)
    }
    let mutable x = Float64x2 {}
    if l == 0 {
        return (x, l)
    }
    x = x.set_elem(0, s[0])
    return (x, l)
}

// Float64x2.store_part stores the elements of x into the slice s.
// It stores as many elements as will fit in s.
// If s has 2 or more elements, the method is equivalent to x.Store.
export function (x: Float64x2).store_part(mutable s: [float]) -> integer {
    let l = s.length()
    if l >= 2 {
        x.store(s)
        return 2
    }
    if l == 0 {
        return 0
    }
    s[0] = x.get_elem(0)
    return l
}
