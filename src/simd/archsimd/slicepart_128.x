// Copyright 2026 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
//go:build goexperiment.simd && (amd64 || arm64 || wasm)

// Translated from go1.27.5 src/simd/archsimd/slicepart_128.go
module archsimd

import unsafe

//go:linkname int16at_p8 simd/archsimd.int16atP8
function int16at_p8(p: &int8) -> &int16 {
    return p as unsafe::Pointer as &int16
}

//go:linkname int32at_p8 simd/archsimd.int32atP8
function int32at_p8(p: &int8) -> &int32 {
    return p as unsafe::Pointer as &int32
}

//go:linkname int64at_p8 simd/archsimd.int64atP8
function int64at_p8(p: &int8) -> &int64 {
    return p as unsafe::Pointer as &int64
}

//go:linkname int32at_p16 simd/archsimd.int32atP16
function int32at_p16(p: &int16) -> &int32 {
    return p as unsafe::Pointer as &int32
}

//go:linkname int64at_p16 simd/archsimd.int64atP16
function int64at_p16(p: &int16) -> &int64 {
    return p as unsafe::Pointer as &int64
}

//go:linkname int64at_p32 simd/archsimd.int64atP32
function int64at_p32(p: &int32) -> &int64 {
    return p as unsafe::Pointer as &int64
}

//go:linkname int32at_p64 simd/archsimd.int32atP64
function int32at_p64(p: &int64) -> &int32 {
    return p as unsafe::Pointer as &int32
}

//go:linkname uint16at_p8 simd/archsimd.uint16atP8
function uint16at_p8(p: &uint8) -> &uint16 {
    return p as unsafe::Pointer as &uint16
}

//go:linkname uint32at_p8 simd/archsimd.uint32atP8
function uint32at_p8(p: &uint8) -> &uint32 {
    return p as unsafe::Pointer as &uint32
}

//go:linkname uint64at_p8 simd/archsimd.uint64atP8
function uint64at_p8(p: &uint8) -> &uint64 {
    return p as unsafe::Pointer as &uint64
}

//go:linkname uint32at_p16 simd/archsimd.uint32atP16
function uint32at_p16(p: &uint16) -> &uint32 {
    return p as unsafe::Pointer as &uint32
}

//go:linkname uint64at_p16 simd/archsimd.uint64atP16
function uint64at_p16(p: &uint16) -> &uint64 {
    return p as unsafe::Pointer as &uint64
}

//go:linkname uint64at_p32 simd/archsimd.uint64atP32
function uint64at_p32(p: &uint32) -> &uint64 {
    return p as unsafe::Pointer as &uint64
}

//go:linkname uint32at_p64 simd/archsimd.uint32atP64
function uint32at_p64(p: &uint64) -> &uint32 {
    return p as unsafe::Pointer as &uint32
}

//go:linkname float64at_p32 simd/archsimd.float64atP32
function float64at_p32(p: &float32) -> &float {
    return p as unsafe::Pointer as &float
}

//go:linkname float32at_p64 simd/archsimd.float32atP64
function float32at_p64(p: &float) -> &float32 {
    return p as unsafe::Pointer as &float32
}

//go:linkname load_uint8x16_part simd/archsimd.LoadUint8x16Part
// load_uint8x16_part loads a Uint8x16 from the slice s.
// If s has fewer than 16 elements, the remaining elements of the vector are filled with zeroes.
// If s has 16 or more elements, the function is equivalent to LoadInt8x16.
export function load_uint8x16_part(mutable s: [uint8]) -> (Uint8x16, integer) {
    let l = s.length()
    if l >= 16 {
        return (load_uint8x16(s), 16)
    }
    let mutable x = Uint8x16 {}
    if l == 0 {
        return (x, 0)
    }
    if l >= 8 {
        x = x.reshape_to_uint64s().set_elem(0, *uint64at_p8(&s[0])).reshape_to_uint8s()
        if l >= 12 {
            x = x.reshape_to_uint32s().set_elem(8 / 4, *uint32at_p8(&s[8])).reshape_to_uint8s()
            if l >= 14 {
                x = x.reshape_to_uint16s().set_elem(12 / 2, *uint16at_p8(&s[12])).reshape_to_uint8s()
                if l == 15 {
                    x = x.set_elem(14, s[14])
                }
            } else if l == 13 {
                x = x.set_elem(12, s[12])
            }
        } else if l >= 10 {
            x = x.reshape_to_uint16s().set_elem(8 / 2, *uint16at_p8(&s[8])).reshape_to_uint8s()
            if l == 11 {
                x = x.set_elem(10, s[10])
            }
        } else if l == 9 {
            x = x.set_elem(8, s[8])
        }
    } else if l >= 4 {
        x = x.reshape_to_uint32s().set_elem(0, *uint32at_p8(&s[0])).reshape_to_uint8s()
        if l >= 6 {
            x = x.reshape_to_uint16s().set_elem(4 / 2, *uint16at_p8(&s[4])).reshape_to_uint8s()
            if l == 7 {
                x = x.set_elem(6, s[6])
            }
        } else if l == 5 {
            x = x.set_elem(4, s[4])
        }
    } else if l >= 2 {
        x = x.reshape_to_uint16s().set_elem(0, *uint16at_p8(&s[0])).reshape_to_uint8s()
        if l == 3 {
            x = x.set_elem(2, s[2])
        }
    } else {
        x = x.set_elem(0, s[0])
    }
    return (x, l)
}

// Uint8x16.store_part stores the elements of x into the slice s.
// It stores as many elements as will fit in s.
// If s has 16 or more elements, the method is equivalent to x.Store.
export function (x: Uint8x16).store_part(mutable s: [uint8]) -> integer {
    let l = s.length()
    if l >= 16 {
        x.store(s)
        return 16
    }
    if l == 0 {
        return 0
    }
    if l >= 8 {
        *uint64at_p8(&s[0]) = x.reshape_to_uint64s().get_elem(0)
        if l >= 12 {
            *uint32at_p8(&s[8]) = x.reshape_to_uint32s().get_elem(8 / 4)
            if l >= 14 {
                *uint16at_p8(&s[12]) = x.reshape_to_uint16s().get_elem(12 / 2)
                if l == 15 {
                    s[14] = x.get_elem(14)
                }
            } else if l == 13 {
                s[12] = x.get_elem(12)
            }
        } else if l >= 10 {
            *uint16at_p8(&s[8]) = x.reshape_to_uint16s().get_elem(8 / 2)
            if l == 11 {
                s[10] = x.get_elem(10)
            }
        } else if l == 9 {
            s[8] = x.get_elem(8)
        }
    } else if l >= 4 {
        *uint32at_p8(&s[0]) = x.reshape_to_uint32s().get_elem(0)
        if l >= 6 {
            *uint16at_p8(&s[4]) = x.reshape_to_uint16s().get_elem(4 / 2)
            if l == 7 {
                s[6] = x.get_elem(6)
            }
        } else if l == 5 {
            s[4] = x.get_elem(4)
        }
    } else if l >= 2 {
        *uint16at_p8(&s[0]) = x.reshape_to_uint16s().get_elem(0)
        if l == 3 {
            s[2] = x.get_elem(2)
        }
    } else {
        s[0] = x.get_elem(0)
    }
    return l
}

//go:linkname load_uint16x8_part simd/archsimd.LoadUint16x8Part
// load_uint16x8_part loads a Uint16x8 from the slice s.
// If s has fewer than 8 elements, the remaining elements of the vector are filled with zeroes.
// If s has 8 or more elements, the function is equivalent to LoadInt16x8.
export function load_uint16x8_part(mutable s: [uint16]) -> (Uint16x8, integer) {
    let l = s.length()
    if l >= 8 {
        return (load_uint16x8(s), 8)
    }
    let mutable x = Uint16x8 {}
    if l == 0 {
        return (x, 0)
    }
    if l >= 4 {
        x = x.reshape_to_uint64s().set_elem(0, *uint64at_p16(&s[0])).reshape_to_uint16s()
        if l >= 6 {
            x = x.reshape_to_uint32s().set_elem(4 / 2, *uint32at_p16(&s[4])).reshape_to_uint16s()
            if l == 7 {
                x = x.set_elem(6, s[6])
            }
        } else if l == 5 {
            x = x.set_elem(4, s[4])
        }
    } else if l >= 2 {
        x = x.reshape_to_uint32s().set_elem(0, *uint32at_p16(&s[0])).reshape_to_uint16s()
        if l == 3 {
            x = x.set_elem(2, s[2])
        }
    } else {
        x = x.set_elem(0, s[0])
    }
    return (x, l)
}

// Uint16x8.store_part stores the elements of x into the slice s.
// It stores as many elements as will fit in s.
// If s has 8 or more elements, the method is equivalent to x.Store.
export function (x: Uint16x8).store_part(mutable s: [uint16]) -> integer {
    let l = s.length()
    if l >= 8 {
        x.store(s)
        return 8
    }
    if l == 0 {
        return 0
    }
    if l >= 4 {
        *uint64at_p16(&s[0]) = x.reshape_to_uint64s().get_elem(0)
        if l >= 6 {
            *uint32at_p16(&s[4]) = x.reshape_to_uint32s().get_elem(4 / 2)
            if l == 7 {
                s[6] = x.get_elem(6)
            }
        } else if l == 5 {
            s[4] = x.get_elem(4)
        }
    } else if l >= 2 {
        *uint32at_p16(&s[0]) = x.reshape_to_uint32s().get_elem(0)
        if l == 3 {
            s[2] = x.get_elem(2)
        }
    } else {
        s[0] = x.get_elem(0)
    }
    return l
}

//go:linkname load_int8x16_part simd/archsimd.LoadInt8x16Part
// load_int8x16_part loads a Int8x16 from the slice s, it returns the loaded vector and the
// number of elements loaded.
// If s has fewer than 16 elements, the remaining elements of the vector are filled with zeroes.
// If s has 16 or more elements, the function is equivalent to LoadInt8x16.
export function load_int8x16_part(mutable s: [int8]) -> (Int8x16, integer) {
    if s.length() == 0 {
        let zero = Int8x16 {}
        return (zero, 0)
    }
    let t = unsafe::slice((&s[0]) as unsafe::Pointer as &uint8, s.length())
    let (v, l) = load_uint8x16_part(t)
    return (v.bits_to_int8(), l)
}

// Int8x16.store_part stores the 16 elements of x into the slice s.
// It stores as many elements as will fit in s.
// If s has 16 or more elements, the method is equivalent to x.Store.
export function (x: Int8x16).store_part(mutable s: [int8]) -> integer {
    if s.length() == 0 {
        return 0
    }
    let t = unsafe::slice((&s[0]) as unsafe::Pointer as &uint8, s.length())
    return x.to_bits().store_part(t)
}

//go:linkname load_int16x8_part simd/archsimd.LoadInt16x8Part
// load_int16x8_part loads a Int16x8 from the slice s, it returns the loaded vector and the
// number of elements loaded.
// If s has fewer than 8 elements, the remaining elements of the vector are filled with zeroes.
// If s has 8 or more elements, the function is equivalent to LoadInt16x8.
export function load_int16x8_part(mutable s: [int16]) -> (Int16x8, integer) {
    if s.length() == 0 {
        let zero = Int16x8 {}
        return (zero, 0)
    }
    let t = unsafe::slice((&s[0]) as unsafe::Pointer as &uint16, s.length())
    let (v, l) = load_uint16x8_part(t)
    return (v.bits_to_int16(), l)
}

// Int16x8.store_part stores the 8 elements of x into the slice s.
// It stores as many elements as will fit in s.
// If s has 8 or more elements, the method is equivalent to x.Store.
export function (x: Int16x8).store_part(mutable s: [int16]) -> integer {
    if s.length() == 0 {
        return 0
    }
    let t = unsafe::slice((&s[0]) as unsafe::Pointer as &uint16, s.length())
    return x.to_bits().store_part(t)
}
