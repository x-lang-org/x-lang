// Copyright 2026 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
//go:build goexperiment.simd && !(amd64 || wasm || arm64)

// Translated from go1.27.5 src/simd/simd_emulated.go
module simd

import internal.strconv
import math
import math.bits
import unsafe as _

//go:linkname vector_bit_size simd.VectorBitSize
// VectorSize returns the bit length of the emulated vector (fixed to 128).
export function vector_bit_size() -> integer {
    return 128
}

//go:linkname emulated simd.Emulated
// emulated returns whether simd is emulated.
export function emulated() -> boolean {
    return true
}

//go:linkname has_hardware_carryless_multiply simd.HasHardwareCarrylessMultiply
// has_hardware_carryless_multiply returns whether this platform
// has a hardware-implemented version of carryless multiply.
// With default GODEBUG=simd settings, if this is false,
// it is emulated and merely slow, but with non-default settings
// this can indicate the possibility of a missing instruction
// that will fail ("SIGILL") if it is executed.
export function has_hardware_carryless_multiply() -> boolean {
    return false
}

interface Number = int8 | int16 | int32 | int64 | uint8 | uint16 | uint32 | uint64 | float32 | float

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
                s += strconv::format_int(e as int64, 10)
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

//go:linkname load_int8s simd.LoadInt8s
// load_int8s loads a slice of int8 into an Int8s vector.
export function load_int8s(s: [int8]) -> Int8s {
    let mutable a: uint64 = 0
    let mutable b: uint64 = 0
    {
        let mutable i = 0
        while i < 16 {
            let val = s[i] as uint8 as uint64
            if i < 8 {
                a |= val << (8 * i)
            } else {
                b |= val << (8 * (i - 8))
            }
            i += 1
        }
    }
    return Int8s { a: a, b: b }
}

//go:linkname load_int8s_part simd.LoadInt8sPart
// load_int8s_part loads a partial slice of int8 into an Int8s vector.
export function load_int8s_part(s: [int8]) -> (Int8s, integer) {
    let mutable a: uint64 = 0
    let mutable b: uint64 = 0
    let mutable n = s.length()
    if n > 16 {
        n = 16
    }
    {
        let mutable i = 0
        while i < n {
            let val = s[i] as uint8 as uint64
            if i < 8 {
                a |= val << (8 * i)
            } else {
                b |= val << (8 * (i - 8))
            }
            i += 1
        }
    }
    return (Int8s { a: a, b: b }, n)
}

function (x: Int8s).get(i: integer) -> int8 {
    if i < 8 {
        return (x.a >> (8 * i)) as int8
    }
    return (x.b >> (8 * (i - 8))) as int8
}

function (mutable x: &Int8s).set(i: integer, v: int8) {
    let val = v as uint8 as uint64
    if i < 8 {
        let mask = (0xff as uint64) << (8 * i)
        x.a = (x.a & ~mask) | (val << (8 * i))
    } else {
        let mask = (0xff as uint64) << (8 * (i - 8))
        x.b = (x.b & ~mask) | (val << (8 * (i - 8)))
    }
}

// Int8s.abs returns the element-wise absolute value of x.
export function (x: Int8s).abs() -> Int8s {
    let res: Int8s = any::zero()
    {
        let mutable i = 0
        while i < 16 {
            let v = x.get(i)
            if v < 0 {
                res.set(i, -v)
            } else {
                res.set(i, v)
            }
            i += 1
        }
    }
    return res
}

// Int8s.add returns the element-wise sum of x and y.
export function (x: Int8s).add(y: Int8s) -> Int8s {
    let res: Int8s = any::zero()
    {
        let mutable i = 0
        while i < 16 {
            res.set(i, x.get(i) + y.get(i))
            i += 1
        }
    }
    return res
}

// Int8s.add_saturated returns the element-wise saturated sum of x and y.
export function (x: Int8s).add_saturated(y: Int8s) -> Int8s {
    let res: Int8s = any::zero()
    {
        let mutable i = 0
        while i < 16 {
            let sum = (x.get(i) as integer) + (y.get(i) as integer)
            if sum > math::MAX_INT8 {
                res.set(i, math::MAX_INT8)
            } else if sum < math::MIN_INT8 {
                res.set(i, math::MIN_INT8)
            } else {
                res.set(i, sum as int8)
            }
            i += 1
        }
    }
    return res
}

// Int8s.and returns the bitwise AND of x and y.
export function (x: Int8s).and(y: Int8s) -> Int8s {
    return Int8s { a: x.a & y.a, b: x.b & y.b }
}

// Int8s.and_not returns the bitwise AND NOT of x and y.
export function (x: Int8s).and_not(y: Int8s) -> Int8s {
    return Int8s { a: x.a & ~y.a, b: x.b & ~y.b }
}

// Int8s.equal returns a mask indicating where x and y are equal.
export function (x: Int8s).equal(y: Int8s) -> Mask8s {
    let res: Mask8s = any::zero()
    {
        let mutable i = 0
        while i < 16 {
            if x.get(i) == y.get(i) {
                res.set(i, true)
            }
            i += 1
        }
    }
    return res
}

// Int8s.greater returns a mask indicating where x is greater than y.
export function (x: Int8s).greater(y: Int8s) -> Mask8s {
    let res: Mask8s = any::zero()
    {
        let mutable i = 0
        while i < 16 {
            if x.get(i) > y.get(i) {
                res.set(i, true)
            }
            i += 1
        }
    }
    return res
}

// Int8s.greater_equal returns a mask indicating where x is greater than or equal to y.
export function (x: Int8s).greater_equal(y: Int8s) -> Mask8s {
    let res: Mask8s = any::zero()
    {
        let mutable i = 0
        while i < 16 {
            if x.get(i) >= y.get(i) {
                res.set(i, true)
            }
            i += 1
        }
    }
    return res
}

// Int8s.less returns a mask indicating where x is less than y.
export function (x: Int8s).less(y: Int8s) -> Mask8s {
    let res: Mask8s = any::zero()
    {
        let mutable i = 0
        while i < 16 {
            if x.get(i) < y.get(i) {
                res.set(i, true)
            }
            i += 1
        }
    }
    return res
}

// Int8s.less_equal returns a mask indicating where x is less than or equal to y.
export function (x: Int8s).less_equal(y: Int8s) -> Mask8s {
    let res: Mask8s = any::zero()
    {
        let mutable i = 0
        while i < 16 {
            if x.get(i) <= y.get(i) {
                res.set(i, true)
            }
            i += 1
        }
    }
    return res
}

// Int8s.not_equal returns a mask indicating where x and y are not equal.
export function (x: Int8s).not_equal(y: Int8s) -> Mask8s {
    let res: Mask8s = any::zero()
    {
        let mutable i = 0
        while i < 16 {
            if x.get(i) != y.get(i) {
                res.set(i, true)
            }
            i += 1
        }
    }
    return res
}

// Int8s.len returns the number of elements in the vector.
export function (x: Int8s).len() -> integer {
    return 16
}

// Int8s.masked returns a new vector with elements from x where mask is true, and zero elsewhere.
export function (x: Int8s).masked(mask: Mask8s) -> Int8s {
    return Int8s { a: x.a & mask.a, b: x.b & mask.b }
}

// Int8s.max returns the element-wise maximum of x and y.
export function (x: Int8s).max(y: Int8s) -> Int8s {
    let res: Int8s = any::zero()
    {
        let mutable i = 0
        while i < 16 {
            let vx = x.get(i)
            let vy = y.get(i)
            if vx > vy {
                res.set(i, vx)
            } else {
                res.set(i, vy)
            }
            i += 1
        }
    }
    return res
}

// Int8s.mul returns the element-wise product of x and y.
export function (x: Int8s).mul(y: Int8s) -> Int8s {
    let res: Int8s = any::zero()
    {
        let mutable i = 0
        while i < 16 {
            res.set(i, x.get(i) * y.get(i))
            i += 1
        }
    }
    return res
}

// Int8s.if_else returns a new vector with elements from x where mask is true, and y where mask is false.
export function (x: Int8s).if_else(mask: Mask8s, y: Int8s) -> Int8s {
    return Int8s { a: (x.a & mask.a) | (y.a & ~mask.a), b: (x.b & mask.b) | (y.b & ~mask.b) }
}

// Int8s.min returns the element-wise minimum of x and y.
export function (x: Int8s).min(y: Int8s) -> Int8s {
    let res: Int8s = any::zero()
    {
        let mutable i = 0
        while i < 16 {
            let vx = x.get(i)
            let vy = y.get(i)
            if vx < vy {
                res.set(i, vx)
            } else {
                res.set(i, vy)
            }
            i += 1
        }
    }
    return res
}

// Int8s.neg returns the element-wise negation of x.
export function (x: Int8s).neg() -> Int8s {
    let res: Int8s = any::zero()
    {
        let mutable i = 0
        while i < 16 {
            res.set(i, -x.get(i))
            i += 1
        }
    }
    return res
}

// Int8s.not returns the bitwise NOT of x.
export function (x: Int8s).not() -> Int8s {
    return Int8s { a: ~x.a, b: ~x.b }
}

// Int8s.or returns the bitwise OR of x and y.
export function (x: Int8s).or(y: Int8s) -> Int8s {
    return Int8s { a: x.a | y.a, b: x.b | y.b }
}

// Int8s.store stores the vector elements into the slice s.
export function (x: Int8s).store(mutable s: [int8]) {
    {
        let mutable i = 0
        while i < 16 and i < s.length() {
            s[i] = x.get(i)
            i += 1
        }
    }
}

// Int8s.store_part stores a partial vector into the slice s.
export function (x: Int8s).store_part(s: [int8]) -> integer {
    x.store(s)
    return min(s.length(), x.len())
}

// Int8s.string returns a string representation of the vector.
export function (x: Int8s).string() -> string {
    let mutable parts: [int8; 16] = ([int8; 16])::zero()
    {
        let mutable i = 0
        while i < 16 {
            parts[i] = x.get(i)
            i += 1
        }
    }
    return slice_to_string(parts[..])
}

// Int8s.sub returns the element-wise difference of x and y.
export function (x: Int8s).sub(y: Int8s) -> Int8s {
    let res: Int8s = any::zero()
    {
        let mutable i = 0
        while i < 16 {
            res.set(i, x.get(i) - y.get(i))
            i += 1
        }
    }
    return res
}

// Int8s.sub_saturated returns the element-wise saturated difference of x and y.
export function (x: Int8s).sub_saturated(y: Int8s) -> Int8s {
    let res: Int8s = any::zero()
    {
        let mutable i = 0
        while i < 16 {
            let diff = (x.get(i) as integer) - (y.get(i) as integer)
            if diff > math::MAX_INT8 {
                res.set(i, math::MAX_INT8)
            } else if diff < math::MIN_INT8 {
                res.set(i, math::MIN_INT8)
            } else {
                res.set(i, diff as int8)
            }
            i += 1
        }
    }
    return res
}

// Int8s.to_mask returns a mask representation of the vector.
export function (x: Int8s).to_mask() -> Mask8s {
    let res: Mask8s = any::zero()
    {
        let mutable i = 0
        while i < 16 {
            if x.get(i) != 0 {
                res.set(i, true)
            }
            i += 1
        }
    }
    return res
}

// Int8s.xor returns the bitwise XOR of x and y.
export function (x: Int8s).xor(y: Int8s) -> Int8s {
    return Int8s { a: x.a ^ y.a, b: x.b ^ y.b }
}

// Int8s.convert_to_uint8 converts the vector elements to uint8.
export function (x: Int8s).convert_to_uint8() -> Uint8s {
    return Uint8s { a: x.a, b: x.b }
}

// Int8s.to_bits reinterprets the vector bits as a Uint8s vector.
export function (x: Int8s).to_bits() -> Uint8s {
    return Uint8s { a: x.a, b: x.b }
}

//go:linkname load_int16s simd.LoadInt16s
// load_int16s loads a slice of int16 into an Int16s vector.
export function load_int16s(s: [int16]) -> Int16s {
    let mutable a: uint64 = 0
    let mutable b: uint64 = 0
    {
        let mutable i = 0
        while i < 8 {
            let val = s[i] as uint16 as uint64
            if i < 4 {
                a |= val << (16 * i)
            } else {
                b |= val << (16 * (i - 4))
            }
            i += 1
        }
    }
    return Int16s { a: a, b: b }
}

//go:linkname load_int16s_part simd.LoadInt16sPart
// load_int16s_part loads a partial slice of int16 into an Int16s vector.
export function load_int16s_part(s: [int16]) -> (Int16s, integer) {
    let mutable a: uint64 = 0
    let mutable b: uint64 = 0
    let mutable n = s.length()
    if n > 8 {
        n = 8
    }
    {
        let mutable i = 0
        while i < n {
            let val = s[i] as uint16 as uint64
            if i < 4 {
                a |= val << (16 * i)
            } else {
                b |= val << (16 * (i - 4))
            }
            i += 1
        }
    }
    return (Int16s { a: a, b: b }, n)
}

function (x: Int16s).get(i: integer) -> int16 {
    if i < 4 {
        return (x.a >> (16 * i)) as int16
    }
    return (x.b >> (16 * (i - 4))) as int16
}

function (mutable x: &Int16s).set(i: integer, v: int16) {
    let val = v as uint16 as uint64
    if i < 4 {
        let mask = (0xffff as uint64) << (16 * i)
        x.a = (x.a & ~mask) | (val << (16 * i))
    } else {
        let mask = (0xffff as uint64) << (16 * (i - 4))
        x.b = (x.b & ~mask) | (val << (16 * (i - 4)))
    }
}

// Int16s.abs returns the element-wise absolute value of x.
export function (x: Int16s).abs() -> Int16s {
    let res: Int16s = any::zero()
    {
        let mutable i = 0
        while i < 8 {
            let v = x.get(i)
            if v < 0 {
                res.set(i, -v)
            } else {
                res.set(i, v)
            }
            i += 1
        }
    }
    return res
}

// Int16s.add returns the element-wise sum of x and y.
export function (x: Int16s).add(y: Int16s) -> Int16s {
    let res: Int16s = any::zero()
    {
        let mutable i = 0
        while i < 8 {
            res.set(i, x.get(i) + y.get(i))
            i += 1
        }
    }
    return res
}

// Int16s.add_saturated returns the element-wise saturated sum of x and y.
export function (x: Int16s).add_saturated(y: Int16s) -> Int16s {
    let res: Int16s = any::zero()
    {
        let mutable i = 0
        while i < 8 {
            let sum = (x.get(i) as integer) + (y.get(i) as integer)
            if sum > math::MAX_INT16 {
                res.set(i, math::MAX_INT16)
            } else if sum < math::MIN_INT16 {
                res.set(i, math::MIN_INT16)
            } else {
                res.set(i, sum as int16)
            }
            i += 1
        }
    }
    return res
}

// Int16s.and returns the bitwise AND of x and y.
export function (x: Int16s).and(y: Int16s) -> Int16s {
    return Int16s { a: x.a & y.a, b: x.b & y.b }
}

// Int16s.and_not returns the bitwise AND NOT of x and y.
export function (x: Int16s).and_not(y: Int16s) -> Int16s {
    return Int16s { a: x.a & ~y.a, b: x.b & ~y.b }
}

// Int16s.equal returns a mask indicating where x and y are equal.
export function (x: Int16s).equal(y: Int16s) -> Mask16s {
    let res: Mask16s = any::zero()
    {
        let mutable i = 0
        while i < 8 {
            if x.get(i) == y.get(i) {
                res.set(i, true)
            }
            i += 1
        }
    }
    return res
}

// Int16s.greater returns a mask indicating where x is greater than y.
export function (x: Int16s).greater(y: Int16s) -> Mask16s {
    let res: Mask16s = any::zero()
    {
        let mutable i = 0
        while i < 8 {
            if x.get(i) > y.get(i) {
                res.set(i, true)
            }
            i += 1
        }
    }
    return res
}

// Int16s.greater_equal returns a mask indicating where x is greater than or equal to y.
export function (x: Int16s).greater_equal(y: Int16s) -> Mask16s {
    let res: Mask16s = any::zero()
    {
        let mutable i = 0
        while i < 8 {
            if x.get(i) >= y.get(i) {
                res.set(i, true)
            }
            i += 1
        }
    }
    return res
}

// Int16s.less returns a mask indicating where x is less than y.
export function (x: Int16s).less(y: Int16s) -> Mask16s {
    let res: Mask16s = any::zero()
    {
        let mutable i = 0
        while i < 8 {
            if x.get(i) < y.get(i) {
                res.set(i, true)
            }
            i += 1
        }
    }
    return res
}

// Int16s.less_equal returns a mask indicating where x is less than or equal to y.
export function (x: Int16s).less_equal(y: Int16s) -> Mask16s {
    let res: Mask16s = any::zero()
    {
        let mutable i = 0
        while i < 8 {
            if x.get(i) <= y.get(i) {
                res.set(i, true)
            }
            i += 1
        }
    }
    return res
}

// Int16s.not_equal returns a mask indicating where x and y are not equal.
export function (x: Int16s).not_equal(y: Int16s) -> Mask16s {
    let res: Mask16s = any::zero()
    {
        let mutable i = 0
        while i < 8 {
            if x.get(i) != y.get(i) {
                res.set(i, true)
            }
            i += 1
        }
    }
    return res
}

// Int16s.len returns the number of elements in the vector.
export function (x: Int16s).len() -> integer {
    return 8
}

// Int16s.masked returns a new vector with elements from x where mask is true, and zero elsewhere.
export function (x: Int16s).masked(mask: Mask16s) -> Int16s {
    return Int16s { a: x.a & mask.a, b: x.b & mask.b }
}

// Int16s.max returns the element-wise maximum of x and y.
export function (x: Int16s).max(y: Int16s) -> Int16s {
    let res: Int16s = any::zero()
    {
        let mutable i = 0
        while i < 8 {
            let vx = x.get(i)
            let vy = y.get(i)
            if vx > vy {
                res.set(i, vx)
            } else {
                res.set(i, vy)
            }
            i += 1
        }
    }
    return res
}

// Int16s.if_else returns a new vector with elements from x where mask is true, and y where mask is false.
export function (x: Int16s).if_else(mask: Mask16s, y: Int16s) -> Int16s {
    return Int16s { a: (x.a & mask.a) | (y.a & ~mask.a), b: (x.b & mask.b) | (y.b & ~mask.b) }
}

// Int16s.min returns the element-wise minimum of x and y.
export function (x: Int16s).min(y: Int16s) -> Int16s {
    let res: Int16s = any::zero()
    {
        let mutable i = 0
        while i < 8 {
            let vx = x.get(i)
            let vy = y.get(i)
            if vx < vy {
                res.set(i, vx)
            } else {
                res.set(i, vy)
            }
            i += 1
        }
    }
    return res
}

// Int16s.mul returns the element-wise product of x and y.
export function (x: Int16s).mul(y: Int16s) -> Int16s {
    let res: Int16s = any::zero()
    {
        let mutable i = 0
        while i < 8 {
            res.set(i, x.get(i) * y.get(i))
            i += 1
        }
    }
    return res
}

// Int16s.neg returns the element-wise negation of x.
export function (x: Int16s).neg() -> Int16s {
    let res: Int16s = any::zero()
    {
        let mutable i = 0
        while i < 8 {
            res.set(i, -x.get(i))
            i += 1
        }
    }
    return res
}

// Int16s.not returns the bitwise NOT of x.
export function (x: Int16s).not() -> Int16s {
    return Int16s { a: ~x.a, b: ~x.b }
}

// Int16s.or returns the bitwise OR of x and y.
export function (x: Int16s).or(y: Int16s) -> Int16s {
    return Int16s { a: x.a | y.a, b: x.b | y.b }
}

// Int16s.shift_all_left shifts all elements left by y bits.
export function (x: Int16s).shift_all_left(y: uint64) -> Int16s {
    let res: Int16s = any::zero()
    {
        let mutable i = 0
        while i < 8 {
            res.set(i, x.get(i) << y)
            i += 1
        }
    }
    return res
}

// Int16s.shift_all_right shifts all elements right by y bits.
export function (x: Int16s).shift_all_right(y: uint64) -> Int16s {
    let res: Int16s = any::zero()
    {
        let mutable i = 0
        while i < 8 {
            res.set(i, x.get(i) >> y)
            i += 1
        }
    }
    return res
}

// Int16s.rotate_all_left rotates all elements left by dist bits.
export function (x: Int16s).rotate_all_left(dist: uint64) -> Int16s {
    let res: Int16s = any::zero()
    let d = dist & 15
    {
        let mutable i = 0
        while i < 8 {
            let u = x.get(i) as uint16
            let r = (u << d) | (u >> ((16 - d) & 15))
            res.set(i, r as int16)
            i += 1
        }
    }
    return res
}

// Int16s.rotate_all_right rotates all elements right by dist bits.
export function (x: Int16s).rotate_all_right(dist: uint64) -> Int16s {
    let res: Int16s = any::zero()
    let d = dist & 15
    {
        let mutable i = 0
        while i < 8 {
            let u = x.get(i) as uint16
            let r = (u >> d) | (u << ((16 - d) & 15))
            res.set(i, r as int16)
            i += 1
        }
    }
    return res
}

// Int16s.store stores the vector elements into the slice s.
export function (x: Int16s).store(mutable s: [int16]) {
    {
        let mutable i = 0
        while i < 8 and i < s.length() {
            s[i] = x.get(i)
            i += 1
        }
    }
}

// Int16s.store_part stores a partial vector into the slice s.
export function (x: Int16s).store_part(s: [int16]) -> integer {
    x.store(s)
    return min(s.length(), x.len())
}

// Int16s.string returns a string representation of the vector.
export function (x: Int16s).string() -> string {
    let mutable parts: [int16; 8] = ([int16; 8])::zero()
    {
        let mutable i = 0
        while i < 8 {
            parts[i] = x.get(i)
            i += 1
        }
    }
    return slice_to_string(parts[..])
}

// Int16s.sub returns the element-wise difference of x and y.
export function (x: Int16s).sub(y: Int16s) -> Int16s {
    let res: Int16s = any::zero()
    {
        let mutable i = 0
        while i < 8 {
            res.set(i, x.get(i) - y.get(i))
            i += 1
        }
    }
    return res
}

// Int16s.sub_saturated returns the element-wise saturated difference of x and y.
export function (x: Int16s).sub_saturated(y: Int16s) -> Int16s {
    let res: Int16s = any::zero()
    {
        let mutable i = 0
        while i < 8 {
            let diff = (x.get(i) as integer) - (y.get(i) as integer)
            if diff > math::MAX_INT16 {
                res.set(i, math::MAX_INT16)
            } else if diff < math::MIN_INT16 {
                res.set(i, math::MIN_INT16)
            } else {
                res.set(i, diff as int16)
            }
            i += 1
        }
    }
    return res
}

// Int16s.to_mask returns a mask representation of the vector.
export function (x: Int16s).to_mask() -> Mask16s {
    let res: Mask16s = any::zero()
    {
        let mutable i = 0
        while i < 8 {
            if x.get(i) != 0 {
                res.set(i, true)
            }
            i += 1
        }
    }
    return res
}

// Int16s.xor returns the bitwise XOR of x and y.
export function (x: Int16s).xor(y: Int16s) -> Int16s {
    return Int16s { a: x.a ^ y.a, b: x.b ^ y.b }
}

// Int16s.convert_to_uint16 converts the vector elements to uint16.
export function (x: Int16s).convert_to_uint16() -> Uint16s {
    return Uint16s { a: x.a, b: x.b }
}

// Int16s.to_bits reinterprets the vector bits as a Uint16s vector.
export function (x: Int16s).to_bits() -> Uint16s {
    return Uint16s { a: x.a, b: x.b }
}

//go:linkname load_int32s simd.LoadInt32s
// load_int32s loads a slice of int32 into an Int32s vector.
export function load_int32s(s: [int32]) -> Int32s {
    let mutable a: uint64 = 0
    let mutable b: uint64 = 0
    {
        let mutable i = 0
        while i < 4 {
            let val = s[i] as uint32 as uint64
            if i < 2 {
                a |= val << (32 * i)
            } else {
                b |= val << (32 * (i - 2))
            }
            i += 1
        }
    }
    return Int32s { a: a, b: b }
}

//go:linkname load_int32s_part simd.LoadInt32sPart
// load_int32s_part loads a partial slice of int32 into an Int32s vector.
export function load_int32s_part(s: [int32]) -> (Int32s, integer) {
    let mutable a: uint64 = 0
    let mutable b: uint64 = 0
    let mutable n = s.length()
    if n > 4 {
        n = 4
    }
    {
        let mutable i = 0
        while i < n {
            let val = s[i] as uint32 as uint64
            if i < 2 {
                a |= val << (32 * i)
            } else {
                b |= val << (32 * (i - 2))
            }
            i += 1
        }
    }
    return (Int32s { a: a, b: b }, n)
}

function (x: Int32s).get(i: integer) -> int32 {
    if i < 2 {
        return (x.a >> (32 * i)) as int32
    }
    return (x.b >> (32 * (i - 2))) as int32
}

function (mutable x: &Int32s).set(i: integer, v: int32) {
    let val = v as uint32 as uint64
    if i < 2 {
        let mask = (0xffffffff as uint64) << (32 * i)
        x.a = (x.a & ~mask) | (val << (32 * i))
    } else {
        let mask = (0xffffffff as uint64) << (32 * (i - 2))
        x.b = (x.b & ~mask) | (val << (32 * (i - 2)))
    }
}

// Int32s.abs returns the element-wise absolute value of x.
export function (x: Int32s).abs() -> Int32s {
    let res: Int32s = any::zero()
    {
        let mutable i = 0
        while i < 4 {
            let v = x.get(i)
            if v < 0 {
                res.set(i, -v)
            } else {
                res.set(i, v)
            }
            i += 1
        }
    }
    return res
}

// Int32s.add returns the element-wise sum of x and y.
export function (x: Int32s).add(y: Int32s) -> Int32s {
    let res: Int32s = any::zero()
    {
        let mutable i = 0
        while i < 4 {
            res.set(i, x.get(i) + y.get(i))
            i += 1
        }
    }
    return res
}

// Int32s.and returns the bitwise AND of x and y.
export function (x: Int32s).and(y: Int32s) -> Int32s {
    return Int32s { a: x.a & y.a, b: x.b & y.b }
}

// Int32s.and_not returns the bitwise AND NOT of x and y.
export function (x: Int32s).and_not(y: Int32s) -> Int32s {
    return Int32s { a: x.a & ~y.a, b: x.b & ~y.b }
}

// Int32s.convert_to_float32 converts the vector elements to float32.
export function (x: Int32s).convert_to_float32() -> Float32s {
    let res: Float32s = any::zero()
    {
        let mutable i = 0
        while i < 4 {
            res.set(i, x.get(i) as float32)
            i += 1
        }
    }
    return res
}

// Int32s.equal returns a mask indicating where x and y are equal.
export function (x: Int32s).equal(y: Int32s) -> Mask32s {
    let res: Mask32s = any::zero()
    {
        let mutable i = 0
        while i < 4 {
            if x.get(i) == y.get(i) {
                res.set(i, true)
            }
            i += 1
        }
    }
    return res
}

// Int32s.greater returns a mask indicating where x is greater than y.
export function (x: Int32s).greater(y: Int32s) -> Mask32s {
    let res: Mask32s = any::zero()
    {
        let mutable i = 0
        while i < 4 {
            if x.get(i) > y.get(i) {
                res.set(i, true)
            }
            i += 1
        }
    }
    return res
}

// Int32s.greater_equal returns a mask indicating where x is greater than or equal to y.
export function (x: Int32s).greater_equal(y: Int32s) -> Mask32s {
    let res: Mask32s = any::zero()
    {
        let mutable i = 0
        while i < 4 {
            if x.get(i) >= y.get(i) {
                res.set(i, true)
            }
            i += 1
        }
    }
    return res
}

// Int32s.less returns a mask indicating where x is less than y.
export function (x: Int32s).less(y: Int32s) -> Mask32s {
    let res: Mask32s = any::zero()
    {
        let mutable i = 0
        while i < 4 {
            if x.get(i) < y.get(i) {
                res.set(i, true)
            }
            i += 1
        }
    }
    return res
}

// Int32s.less_equal returns a mask indicating where x is less than or equal to y.
export function (x: Int32s).less_equal(y: Int32s) -> Mask32s {
    let res: Mask32s = any::zero()
    {
        let mutable i = 0
        while i < 4 {
            if x.get(i) <= y.get(i) {
                res.set(i, true)
            }
            i += 1
        }
    }
    return res
}

// Int32s.not_equal returns a mask indicating where x and y are not equal.
export function (x: Int32s).not_equal(y: Int32s) -> Mask32s {
    let res: Mask32s = any::zero()
    {
        let mutable i = 0
        while i < 4 {
            if x.get(i) != y.get(i) {
                res.set(i, true)
            }
            i += 1
        }
    }
    return res
}

// Int32s.len returns the number of elements in the vector.
export function (x: Int32s).len() -> integer {
    return 4
}

// Int32s.masked returns a new vector with elements from x where mask is true, and zero elsewhere.
export function (x: Int32s).masked(mask: Mask32s) -> Int32s {
    return Int32s { a: x.a & mask.a, b: x.b & mask.b }
}

// Int32s.max returns the element-wise maximum of x and y.
export function (x: Int32s).max(y: Int32s) -> Int32s {
    let res: Int32s = any::zero()
    {
        let mutable i = 0
        while i < 4 {
            let vx = x.get(i)
            let vy = y.get(i)
            if vx > vy {
                res.set(i, vx)
            } else {
                res.set(i, vy)
            }
            i += 1
        }
    }
    return res
}

// Int32s.if_else returns a new vector with elements from x where mask is true, and y where mask is false.
export function (x: Int32s).if_else(mask: Mask32s, y: Int32s) -> Int32s {
    return Int32s { a: (x.a & mask.a) | (y.a & ~mask.a), b: (x.b & mask.b) | (y.b & ~mask.b) }
}

// Int32s.min returns the element-wise minimum of x and y.
export function (x: Int32s).min(y: Int32s) -> Int32s {
    let res: Int32s = any::zero()
    {
        let mutable i = 0
        while i < 4 {
            let vx = x.get(i)
            let vy = y.get(i)
            if vx < vy {
                res.set(i, vx)
            } else {
                res.set(i, vy)
            }
            i += 1
        }
    }
    return res
}

// Int32s.mul returns the element-wise product of x and y.
export function (x: Int32s).mul(y: Int32s) -> Int32s {
    let res: Int32s = any::zero()
    {
        let mutable i = 0
        while i < 4 {
            res.set(i, x.get(i) * y.get(i))
            i += 1
        }
    }
    return res
}

// Int32s.neg returns the element-wise negation of x.
export function (x: Int32s).neg() -> Int32s {
    let res: Int32s = any::zero()
    {
        let mutable i = 0
        while i < 4 {
            res.set(i, -x.get(i))
            i += 1
        }
    }
    return res
}

// Int32s.not returns the bitwise NOT of x.
export function (x: Int32s).not() -> Int32s {
    return Int32s { a: ~x.a, b: ~x.b }
}

// Int32s.or returns the bitwise OR of x and y.
export function (x: Int32s).or(y: Int32s) -> Int32s {
    return Int32s { a: x.a | y.a, b: x.b | y.b }
}

// Int32s.shift_all_left shifts all elements left by y bits.
export function (x: Int32s).shift_all_left(y: uint64) -> Int32s {
    let res: Int32s = any::zero()
    {
        let mutable i = 0
        while i < 4 {
            res.set(i, x.get(i) << y)
            i += 1
        }
    }
    return res
}

// Int32s.shift_all_right shifts all elements right by y bits.
export function (x: Int32s).shift_all_right(y: uint64) -> Int32s {
    let res: Int32s = any::zero()
    {
        let mutable i = 0
        while i < 4 {
            res.set(i, x.get(i) >> y)
            i += 1
        }
    }
    return res
}

// Int32s.rotate_all_left rotates all elements left by dist bits.
export function (x: Int32s).rotate_all_left(dist: uint64) -> Int32s {
    let res: Int32s = any::zero()
    let d = dist & 31
    {
        let mutable i = 0
        while i < 4 {
            let u = x.get(i) as uint32
            let r = (u << d) | (u >> ((32 - d) & 31))
            res.set(i, r as int32)
            i += 1
        }
    }
    return res
}

// Int32s.rotate_all_right rotates all elements right by dist bits.
export function (x: Int32s).rotate_all_right(dist: uint64) -> Int32s {
    let res: Int32s = any::zero()
    let d = dist & 31
    {
        let mutable i = 0
        while i < 4 {
            let u = x.get(i) as uint32
            let r = (u >> d) | (u << ((32 - d) & 31))
            res.set(i, r as int32)
            i += 1
        }
    }
    return res
}

// Int32s.store stores the vector elements into the slice s.
export function (x: Int32s).store(mutable s: [int32]) {
    {
        let mutable i = 0
        while i < 4 and i < s.length() {
            s[i] = x.get(i)
            i += 1
        }
    }
}

// Int32s.store_part stores a partial vector into the slice s.
export function (x: Int32s).store_part(s: [int32]) -> integer {
    x.store(s)
    return min(s.length(), x.len())
}

// Int32s.string returns a string representation of the vector.
export function (x: Int32s).string() -> string {
    let mutable parts: [int32; 4] = ([int32; 4])::zero()
    {
        let mutable i = 0
        while i < 4 {
            parts[i] = x.get(i)
            i += 1
        }
    }
    return slice_to_string(parts[..])
}

// Int32s.sub returns the element-wise difference of x and y.
export function (x: Int32s).sub(y: Int32s) -> Int32s {
    let res: Int32s = any::zero()
    {
        let mutable i = 0
        while i < 4 {
            res.set(i, x.get(i) - y.get(i))
            i += 1
        }
    }
    return res
}

// Int32s.to_mask returns a mask representation of the vector.
export function (x: Int32s).to_mask() -> Mask32s {
    let res: Mask32s = any::zero()
    {
        let mutable i = 0
        while i < 4 {
            if x.get(i) != 0 {
                res.set(i, true)
            }
            i += 1
        }
    }
    return res
}

// Int32s.xor returns the bitwise XOR of x and y.
export function (x: Int32s).xor(y: Int32s) -> Int32s {
    return Int32s { a: x.a ^ y.a, b: x.b ^ y.b }
}

// Int32s.convert_to_uint32 converts the vector elements to uint32.
export function (x: Int32s).convert_to_uint32() -> Uint32s {
    return Uint32s { a: x.a, b: x.b }
}

// Int32s.to_bits reinterprets the vector bits as a Uint32s vector.
export function (x: Int32s).to_bits() -> Uint32s {
    return Uint32s { a: x.a, b: x.b }
}

//go:linkname load_int64s simd.LoadInt64s
// load_int64s loads a slice of int64 into an Int64s vector.
export function load_int64s(s: [int64]) -> Int64s {
    let mutable a: uint64 = 0
    let mutable b: uint64 = 0
    a = s[0] as uint64
    b = s[1] as uint64
    return Int64s { a: a, b: b }
}

//go:linkname load_int64s_part simd.LoadInt64sPart
// load_int64s_part loads a partial slice of int64 into an Int64s vector.
export function load_int64s_part(s: [int64]) -> (Int64s, integer) {
    let mutable a: uint64 = 0
    let mutable b: uint64 = 0
    if s.length() > 0 {
        a = s[0] as uint64
    }
    if s.length() > 1 {
        b = s[1] as uint64
    }
    return (Int64s { a: a, b: b }, s.length())
}

function (x: Int64s).get(i: integer) -> int64 {
    if i == 0 {
        return x.a as int64
    }
    return x.b as int64
}

function (mutable x: &Int64s).set(i: integer, v: int64) {
    if i == 0 {
        x.a = v as uint64
    } else {
        x.b = v as uint64
    }
}

// Int64s.add returns the element-wise sum of x and y.
export function (x: Int64s).add(y: Int64s) -> Int64s {
    return Int64s { a: x.a + y.a, b: x.b + y.b }
}

// Int64s.and returns the bitwise AND of x and y.
export function (x: Int64s).and(y: Int64s) -> Int64s {
    return Int64s { a: x.a & y.a, b: x.b & y.b }
}

// Int64s.and_not returns the bitwise AND NOT of x and y.
export function (x: Int64s).and_not(y: Int64s) -> Int64s {
    return Int64s { a: x.a & ~y.a, b: x.b & ~y.b }
}

// Int64s.equal returns a mask indicating where x and y are equal.
export function (x: Int64s).equal(y: Int64s) -> Mask64s {
    let mutable res: Mask64s = any::zero()
    if x.a == y.a {
        res.a = ~(0 as uint64)
    }
    if x.b == y.b {
        res.b = ~(0 as uint64)
    }
    return res
}

// Int64s.greater returns a mask indicating where x is greater than y.
export function (x: Int64s).greater(y: Int64s) -> Mask64s {
    let mutable res: Mask64s = any::zero()
    if x.a as int64 > y.a as int64 {
        res.a = ~(0 as uint64)
    }
    if x.b as int64 > y.b as int64 {
        res.b = ~(0 as uint64)
    }
    return res
}

// Int64s.greater_equal returns a mask indicating where x is greater than or equal to y.
export function (x: Int64s).greater_equal(y: Int64s) -> Mask64s {
    let mutable res: Mask64s = any::zero()
    if x.a as int64 >= y.a as int64 {
        res.a = ~(0 as uint64)
    }
    if x.b as int64 >= y.b as int64 {
        res.b = ~(0 as uint64)
    }
    return res
}

// Int64s.less returns a mask indicating where x is less than y.
export function (x: Int64s).less(y: Int64s) -> Mask64s {
    let mutable res: Mask64s = any::zero()
    if x.a as int64 < y.a as int64 {
        res.a = ~(0 as uint64)
    }
    if x.b as int64 < y.b as int64 {
        res.b = ~(0 as uint64)
    }
    return res
}

// Int64s.less_equal returns a mask indicating where x is less than or equal to y.
export function (x: Int64s).less_equal(y: Int64s) -> Mask64s {
    let mutable res: Mask64s = any::zero()
    if x.a as int64 <= y.a as int64 {
        res.a = ~(0 as uint64)
    }
    if x.b as int64 <= y.b as int64 {
        res.b = ~(0 as uint64)
    }
    return res
}

// Int64s.not_equal returns a mask indicating where x and y are not equal.
export function (x: Int64s).not_equal(y: Int64s) -> Mask64s {
    let mutable res: Mask64s = any::zero()
    if x.a != y.a {
        res.a = ~(0 as uint64)
    }
    if x.b != y.b {
        res.b = ~(0 as uint64)
    }
    return res
}

// Int64s.len returns the number of elements in the vector.
export function (x: Int64s).len() -> integer {
    return 2
}

// Int64s.masked returns a new vector with elements from x where mask is true, and zero elsewhere.
export function (x: Int64s).masked(mask: Mask64s) -> Int64s {
    return Int64s { a: x.a & mask.a, b: x.b & mask.b }
}

// Int64s.if_else returns a new vector with elements from x where mask is true, and y where mask is false.
export function (x: Int64s).if_else(mask: Mask64s, y: Int64s) -> Int64s {
    return Int64s { a: (x.a & mask.a) | (y.a & ~mask.a), b: (x.b & mask.b) | (y.b & ~mask.b) }
}

// Int64s.neg returns the element-wise negation of x.
export function (x: Int64s).neg() -> Int64s {
    return Int64s { a: (-(x.a as int64)) as uint64, b: (-(x.b as int64)) as uint64 }
}

// Int64s.not returns the bitwise NOT of x.
export function (x: Int64s).not() -> Int64s {
    return Int64s { a: ~x.a, b: ~x.b }
}

// Int64s.or returns the bitwise OR of x and y.
export function (x: Int64s).or(y: Int64s) -> Int64s {
    return Int64s { a: x.a | y.a, b: x.b | y.b }
}

// Int64s.shift_all_left shifts all elements left by y bits.
export function (x: Int64s).shift_all_left(y: uint64) -> Int64s {
    return Int64s { a: x.a << y, b: x.b << y }
}

// Int64s.rotate_all_left rotates all elements left by dist bits.
export function (x: Int64s).rotate_all_left(dist: uint64) -> Int64s {
    let d = dist & 63
    return Int64s { a: (x.a << d) | (x.a >> ((64 - d) & 63)), b: (x.b << d) | (x.b >> ((64 - d) & 63)) }
}

// Int64s.rotate_all_right rotates all elements right by dist bits.
export function (x: Int64s).rotate_all_right(dist: uint64) -> Int64s {
    let d = dist & 63
    return Int64s { a: (x.a >> d) | (x.a << ((64 - d) & 63)), b: (x.b >> d) | (x.b << ((64 - d) & 63)) }
}

// Int64s.store stores the vector elements into the slice s.
export function (x: Int64s).store(mutable s: [int64]) {
    if s.length() > 0 {
        s[0] = x.a as int64
    }
    if s.length() > 1 {
        s[1] = x.b as int64
    }
}

// Int64s.store_part stores a partial vector into the slice s.
export function (x: Int64s).store_part(s: [int64]) -> integer {
    x.store(s)
    return min(s.length(), x.len())
}

// Int64s.string returns a string representation of the vector.
export function (x: Int64s).string() -> string {
    return slice_to_string([x.a as int64, x.b as int64])
}

// Int64s.sub returns the element-wise difference of x and y.
export function (x: Int64s).sub(y: Int64s) -> Int64s {
    return Int64s { a: x.a - y.a, b: x.b - y.b }
}

// Int64s.to_mask returns a mask representation of the vector.
export function (x: Int64s).to_mask() -> Mask64s {
    let mutable res: Mask64s = any::zero()
    if x.a != 0 {
        res.a = ~(0 as uint64)
    }
    if x.b != 0 {
        res.b = ~(0 as uint64)
    }
    return res
}

// Int64s.xor returns the bitwise XOR of x and y.
export function (x: Int64s).xor(y: Int64s) -> Int64s {
    return Int64s { a: x.a ^ y.a, b: x.b ^ y.b }
}

// Int64s.convert_to_uint64 converts the vector elements to uint64.
export function (x: Int64s).convert_to_uint64() -> Uint64s {
    return Uint64s { a: x.a, b: x.b }
}

// Int64s.to_bits reinterprets the vector bits as a Uint64s vector.
export function (x: Int64s).to_bits() -> Uint64s {
    return Uint64s { a: x.a, b: x.b }
}

//go:linkname load_uint8s simd.LoadUint8s
// load_uint8s loads a slice of uint8 into an Uint8s vector.
export function load_uint8s(s: [uint8]) -> Uint8s {
    let mutable a: uint64 = 0
    let mutable b: uint64 = 0
    {
        let mutable i = 0
        while i < 16 {
            let val = s[i] as uint64
            if i < 8 {
                a |= val << (8 * i)
            } else {
                b |= val << (8 * (i - 8))
            }
            i += 1
        }
    }
    return Uint8s { a: a, b: b }
}

//go:linkname load_uint8s_part simd.LoadUint8sPart
// load_uint8s_part loads a partial slice of uint8 into an Uint8s vector.
export function load_uint8s_part(s: [uint8]) -> (Uint8s, integer) {
    let mutable a: uint64 = 0
    let mutable b: uint64 = 0
    let mutable n = s.length()
    if n > 16 {
        n = 16
    }
    {
        let mutable i = 0
        while i < n {
            let val = s[i] as uint64
            if i < 8 {
                a |= val << (8 * i)
            } else {
                b |= val << (8 * (i - 8))
            }
            i += 1
        }
    }
    return (Uint8s { a: a, b: b }, n)
}

function (x: Uint8s).get(i: integer) -> uint8 {
    if i < 8 {
        return (x.a >> (8 * i)) as uint8
    }
    return (x.b >> (8 * (i - 8))) as uint8
}

function (mutable x: &Uint8s).set(i: integer, v: uint8) {
    let val = v as uint64
    if i < 8 {
        let mask = (0xff as uint64) << (8 * i)
        x.a = (x.a & ~mask) | (val << (8 * i))
    } else {
        let mask = (0xff as uint64) << (8 * (i - 8))
        x.b = (x.b & ~mask) | (val << (8 * (i - 8)))
    }
}

// Uint8s.add returns the element-wise sum of x and y.
export function (x: Uint8s).add(y: Uint8s) -> Uint8s {
    let res: Uint8s = any::zero()
    {
        let mutable i = 0
        while i < 16 {
            res.set(i, x.get(i) + y.get(i))
            i += 1
        }
    }
    return res
}

// Uint8s.add_saturated returns the element-wise saturated sum of x and y.
export function (x: Uint8s).add_saturated(y: Uint8s) -> Uint8s {
    let res: Uint8s = any::zero()
    {
        let mutable i = 0
        while i < 16 {
            let sum = (x.get(i) as integer) + (y.get(i) as integer)
            if sum > math::MAX_UINT8 {
                res.set(i, math::MAX_UINT8)
            } else {
                res.set(i, sum as uint8)
            }
            i += 1
        }
    }
    return res
}

// Uint8s.and returns the bitwise AND of x and y.
export function (x: Uint8s).and(y: Uint8s) -> Uint8s {
    return Uint8s { a: x.a & y.a, b: x.b & y.b }
}

// Uint8s.and_not returns the bitwise AND NOT of x and y.
export function (x: Uint8s).and_not(y: Uint8s) -> Uint8s {
    return Uint8s { a: x.a & ~y.a, b: x.b & ~y.b }
}

// Uint8s.average returns the element-wise average of x and y.
export function (x: Uint8s).average(y: Uint8s) -> Uint8s {
    let res: Uint8s = any::zero()
    {
        let mutable i = 0
        while i < 16 {
            res.set(i, (((x.get(i) as integer) + (y.get(i) as integer) + 1) >> 1) as uint8)
            i += 1
        }
    }
    return res
}

// Uint8s.equal returns a mask indicating where x and y are equal.
export function (x: Uint8s).equal(y: Uint8s) -> Mask8s {
    let res: Mask8s = any::zero()
    {
        let mutable i = 0
        while i < 16 {
            if x.get(i) == y.get(i) {
                res.set(i, true)
            }
            i += 1
        }
    }
    return res
}

// Uint8s.not_equal returns a mask indicating where x and y are not equal.
export function (x: Uint8s).not_equal(y: Uint8s) -> Mask8s {
    let res: Mask8s = any::zero()
    {
        let mutable i = 0
        while i < 16 {
            if x.get(i) != y.get(i) {
                res.set(i, true)
            }
            i += 1
        }
    }
    return res
}

// Uint8s.len returns the number of elements in the vector.
export function (x: Uint8s).len() -> integer {
    return 16
}

// Uint8s.masked returns a new vector with elements from x where mask is true, and zero elsewhere.
export function (x: Uint8s).masked(mask: Mask8s) -> Uint8s {
    return Uint8s { a: x.a & mask.a, b: x.b & mask.b }
}

// Uint8s.max returns the element-wise maximum of x and y.
export function (x: Uint8s).max(y: Uint8s) -> Uint8s {
    let res: Uint8s = any::zero()
    {
        let mutable i = 0
        while i < 16 {
            let vx = x.get(i)
            let vy = y.get(i)
            if vx > vy {
                res.set(i, vx)
            } else {
                res.set(i, vy)
            }
            i += 1
        }
    }
    return res
}

// Uint8s.if_else returns a new vector with elements from x where mask is true, and y where mask is false.
export function (x: Uint8s).if_else(mask: Mask8s, y: Uint8s) -> Uint8s {
    return Uint8s { a: (x.a & mask.a) | (y.a & ~mask.a), b: (x.b & mask.b) | (y.b & ~mask.b) }
}

// Uint8s.min returns the element-wise minimum of x and y.
export function (x: Uint8s).min(y: Uint8s) -> Uint8s {
    let res: Uint8s = any::zero()
    {
        let mutable i = 0
        while i < 16 {
            let vx = x.get(i)
            let vy = y.get(i)
            if vx < vy {
                res.set(i, vx)
            } else {
                res.set(i, vy)
            }
            i += 1
        }
    }
    return res
}

// Uint8s.mul returns the element-wise product of x and y.
export function (x: Uint8s).mul(y: Uint8s) -> Uint8s {
    let res: Uint8s = any::zero()
    {
        let mutable i = 0
        while i < 16 {
            res.set(i, x.get(i) * y.get(i))
            i += 1
        }
    }
    return res
}

// Uint8s.not returns the bitwise NOT of x.
export function (x: Uint8s).not() -> Uint8s {
    return Uint8s { a: ~x.a, b: ~x.b }
}

// Uint8s.or returns the bitwise OR of x and y.
export function (x: Uint8s).or(y: Uint8s) -> Uint8s {
    return Uint8s { a: x.a | y.a, b: x.b | y.b }
}

// Uint8s.store stores the vector elements into the slice s.
export function (x: Uint8s).store(mutable s: [uint8]) {
    {
        let mutable i = 0
        while i < 16 and i < s.length() {
            s[i] = x.get(i)
            i += 1
        }
    }
}

// Uint8s.store_part stores a partial vector into the slice s.
export function (x: Uint8s).store_part(s: [uint8]) -> integer {
    x.store(s)
    return min(s.length(), x.len())
}

// Uint8s.string returns a string representation of the vector.
export function (x: Uint8s).string() -> string {
    let mutable parts: [uint8; 16] = ([byte; 16])::zero()
    {
        let mutable i = 0
        while i < 16 {
            parts[i] = x.get(i)
            i += 1
        }
    }
    return slice_to_string(parts[..])
}

// Uint8s.sub returns the element-wise difference of x and y.
export function (x: Uint8s).sub(y: Uint8s) -> Uint8s {
    let res: Uint8s = any::zero()
    {
        let mutable i = 0
        while i < 16 {
            res.set(i, x.get(i) - y.get(i))
            i += 1
        }
    }
    return res
}

// Uint8s.sub_saturated returns the element-wise saturated difference of x and y.
export function (x: Uint8s).sub_saturated(y: Uint8s) -> Uint8s {
    let res: Uint8s = any::zero()
    {
        let mutable i = 0
        while i < 16 {
            let vx = x.get(i)
            let vy = y.get(i)
            if vx < vy {
                res.set(i, 0)
            } else {
                res.set(i, vx - vy)
            }
            i += 1
        }
    }
    return res
}

// Uint8s.xor returns the bitwise XOR of x and y.
export function (x: Uint8s).xor(y: Uint8s) -> Uint8s {
    return Uint8s { a: x.a ^ y.a, b: x.b ^ y.b }
}

// Uint8s.bits_to_int8 reinterprets the vector bits as an Int8s vector.
export function (x: Uint8s).bits_to_int8() -> Int8s {
    return Int8s { a: x.a, b: x.b }
}

// Uint8s.convert_to_int8 converts the vector elements to int8.
export function (x: Uint8s).convert_to_int8() -> Int8s {
    return Int8s { a: x.a, b: x.b }
}

// Uint8s.reshape_to_uint16s reinterprets the vector bits as a Uint16s vector.
export function (x: Uint8s).reshape_to_uint16s() -> Uint16s {
    return Uint16s { a: x.a, b: x.b }
}

// Uint8s.reshape_to_uint32s reinterprets the vector bits as a Uint32s vector.
export function (x: Uint8s).reshape_to_uint32s() -> Uint32s {
    return Uint32s { a: x.a, b: x.b }
}

// Uint8s.reshape_to_uint64s reinterprets the vector bits as a Uint64s vector.
export function (x: Uint8s).reshape_to_uint64s() -> Uint64s {
    return Uint64s { a: x.a, b: x.b }
}

//go:linkname load_uint16s simd.LoadUint16s
// load_uint16s loads a slice of uint16 into an Uint16s vector.
export function load_uint16s(s: [uint16]) -> Uint16s {
    let mutable a: uint64 = 0
    let mutable b: uint64 = 0
    {
        let mutable i = 0
        while i < 8 {
            let val = s[i] as uint64
            if i < 4 {
                a |= val << (16 * i)
            } else {
                b |= val << (16 * (i - 4))
            }
            i += 1
        }
    }
    return Uint16s { a: a, b: b }
}

//go:linkname load_uint16s_part simd.LoadUint16sPart
// load_uint16s_part loads a partial slice of uint16 into an Uint16s vector.
export function load_uint16s_part(s: [uint16]) -> (Uint16s, integer) {
    let mutable a: uint64 = 0
    let mutable b: uint64 = 0
    let mutable n = s.length()
    if n > 8 {
        n = 8
    }
    {
        let mutable i = 0
        while i < n {
            let val = s[i] as uint64
            if i < 4 {
                a |= val << (16 * i)
            } else {
                b |= val << (16 * (i - 4))
            }
            i += 1
        }
    }
    return (Uint16s { a: a, b: b }, n)
}

function (x: Uint16s).get(i: integer) -> uint16 {
    if i < 4 {
        return (x.a >> (16 * i)) as uint16
    }
    return (x.b >> (16 * (i - 4))) as uint16
}

function (mutable x: &Uint16s).set(i: integer, v: uint16) {
    let val = v as uint64
    if i < 4 {
        let mask = (0xffff as uint64) << (16 * i)
        x.a = (x.a & ~mask) | (val << (16 * i))
    } else {
        let mask = (0xffff as uint64) << (16 * (i - 4))
        x.b = (x.b & ~mask) | (val << (16 * (i - 4)))
    }
}

// Uint16s.add returns the element-wise sum of x and y.
export function (x: Uint16s).add(y: Uint16s) -> Uint16s {
    let res: Uint16s = any::zero()
    {
        let mutable i = 0
        while i < 8 {
            res.set(i, x.get(i) + y.get(i))
            i += 1
        }
    }
    return res
}

// Uint16s.add_saturated returns the element-wise saturated sum of x and y.
export function (x: Uint16s).add_saturated(y: Uint16s) -> Uint16s {
    let res: Uint16s = any::zero()
    {
        let mutable i = 0
        while i < 8 {
            let sum = (x.get(i) as integer) + (y.get(i) as integer)
            if sum > math::MAX_UINT16 {
                res.set(i, math::MAX_UINT16)
            } else {
                res.set(i, sum as uint16)
            }
            i += 1
        }
    }
    return res
}

// Uint16s.and returns the bitwise AND of x and y.
export function (x: Uint16s).and(y: Uint16s) -> Uint16s {
    return Uint16s { a: x.a & y.a, b: x.b & y.b }
}

// Uint16s.and_not returns the bitwise AND NOT of x and y.
export function (x: Uint16s).and_not(y: Uint16s) -> Uint16s {
    return Uint16s { a: x.a & ~y.a, b: x.b & ~y.b }
}

// Uint16s.average returns the element-wise average of x and y.
export function (x: Uint16s).average(y: Uint16s) -> Uint16s {
    let res: Uint16s = any::zero()
    {
        let mutable i = 0
        while i < 8 {
            res.set(i, (((x.get(i) as integer) + (y.get(i) as integer) + 1) >> 1) as uint16)
            i += 1
        }
    }
    return res
}

// Uint16s.equal returns a mask indicating where x and y are equal.
export function (x: Uint16s).equal(y: Uint16s) -> Mask16s {
    let res: Mask16s = any::zero()
    {
        let mutable i = 0
        while i < 8 {
            if x.get(i) == y.get(i) {
                res.set(i, true)
            }
            i += 1
        }
    }
    return res
}

// Uint16s.greater returns a mask indicating where x is greater than y.
export function (x: Uint16s).greater(y: Uint16s) -> Mask16s {
    let res: Mask16s = any::zero()
    {
        let mutable i = 0
        while i < 8 {
            if x.get(i) > y.get(i) {
                res.set(i, true)
            }
            i += 1
        }
    }
    return res
}

// Uint16s.greater_equal returns a mask indicating where x is greater than or equal to y.
export function (x: Uint16s).greater_equal(y: Uint16s) -> Mask16s {
    let res: Mask16s = any::zero()
    {
        let mutable i = 0
        while i < 8 {
            if x.get(i) >= y.get(i) {
                res.set(i, true)
            }
            i += 1
        }
    }
    return res
}

// Uint16s.less returns a mask indicating where x is less than y.
export function (x: Uint16s).less(y: Uint16s) -> Mask16s {
    let res: Mask16s = any::zero()
    {
        let mutable i = 0
        while i < 8 {
            if x.get(i) < y.get(i) {
                res.set(i, true)
            }
            i += 1
        }
    }
    return res
}

// Uint16s.less_equal returns a mask indicating where x is less than or equal to y.
export function (x: Uint16s).less_equal(y: Uint16s) -> Mask16s {
    let res: Mask16s = any::zero()
    {
        let mutable i = 0
        while i < 8 {
            if x.get(i) <= y.get(i) {
                res.set(i, true)
            }
            i += 1
        }
    }
    return res
}

// Uint16s.not_equal returns a mask indicating where x and y are not equal.
export function (x: Uint16s).not_equal(y: Uint16s) -> Mask16s {
    let res: Mask16s = any::zero()
    {
        let mutable i = 0
        while i < 8 {
            if x.get(i) != y.get(i) {
                res.set(i, true)
            }
            i += 1
        }
    }
    return res
}

// Uint16s.len returns the number of elements in the vector.
export function (x: Uint16s).len() -> integer {
    return 8
}

// Uint16s.masked returns a new vector with elements from x where mask is true, and zero elsewhere.
export function (x: Uint16s).masked(mask: Mask16s) -> Uint16s {
    return Uint16s { a: x.a & mask.a, b: x.b & mask.b }
}

// Uint16s.max returns the element-wise maximum of x and y.
export function (x: Uint16s).max(y: Uint16s) -> Uint16s {
    let res: Uint16s = any::zero()
    {
        let mutable i = 0
        while i < 8 {
            let vx = x.get(i)
            let vy = y.get(i)
            if vx > vy {
                res.set(i, vx)
            } else {
                res.set(i, vy)
            }
            i += 1
        }
    }
    return res
}

// Uint16s.if_else returns a new vector with elements from x where mask is true, and y where mask is false.
export function (x: Uint16s).if_else(mask: Mask16s, y: Uint16s) -> Uint16s {
    return Uint16s { a: (x.a & mask.a) | (y.a & ~mask.a), b: (x.b & mask.b) | (y.b & ~mask.b) }
}

// Uint16s.min returns the element-wise minimum of x and y.
export function (x: Uint16s).min(y: Uint16s) -> Uint16s {
    let res: Uint16s = any::zero()
    {
        let mutable i = 0
        while i < 8 {
            let vx = x.get(i)
            let vy = y.get(i)
            if vx < vy {
                res.set(i, vx)
            } else {
                res.set(i, vy)
            }
            i += 1
        }
    }
    return res
}

// Uint16s.mul returns the element-wise product of x and y.
export function (x: Uint16s).mul(y: Uint16s) -> Uint16s {
    let res: Uint16s = any::zero()
    {
        let mutable i = 0
        while i < 8 {
            res.set(i, x.get(i) * y.get(i))
            i += 1
        }
    }
    return res
}

// Uint16s.not returns the bitwise NOT of x.
export function (x: Uint16s).not() -> Uint16s {
    return Uint16s { a: ~x.a, b: ~x.b }
}

// Uint16s.or returns the bitwise OR of x and y.
export function (x: Uint16s).or(y: Uint16s) -> Uint16s {
    return Uint16s { a: x.a | y.a, b: x.b | y.b }
}

// Uint16s.shift_all_left shifts all elements left by y bits.
export function (x: Uint16s).shift_all_left(y: uint64) -> Uint16s {
    let res: Uint16s = any::zero()
    {
        let mutable i = 0
        while i < 8 {
            res.set(i, x.get(i) << y)
            i += 1
        }
    }
    return res
}

// Uint16s.shift_all_right shifts all elements right by y bits.
export function (x: Uint16s).shift_all_right(y: uint64) -> Uint16s {
    let res: Uint16s = any::zero()
    {
        let mutable i = 0
        while i < 8 {
            res.set(i, x.get(i) >> y)
            i += 1
        }
    }
    return res
}

// Uint16s.rotate_all_left rotates all elements left by dist bits.
export function (x: Uint16s).rotate_all_left(dist: uint64) -> Uint16s {
    let res: Uint16s = any::zero()
    let d = dist & 15
    {
        let mutable i = 0
        while i < 8 {
            let u = x.get(i)
            let r = (u << d) | (u >> ((16 - d) & 15))
            res.set(i, r)
            i += 1
        }
    }
    return res
}

// Uint16s.rotate_all_right rotates all elements right by dist bits.
export function (x: Uint16s).rotate_all_right(dist: uint64) -> Uint16s {
    let res: Uint16s = any::zero()
    let d = dist & 15
    {
        let mutable i = 0
        while i < 8 {
            let u = x.get(i)
            let r = (u >> d) | (u << ((16 - d) & 15))
            res.set(i, r)
            i += 1
        }
    }
    return res
}

// Uint16s.store stores the vector elements into the slice s.
export function (x: Uint16s).store(mutable s: [uint16]) {
    {
        let mutable i = 0
        while i < 8 and i < s.length() {
            s[i] = x.get(i)
            i += 1
        }
    }
}

// Uint16s.store_part stores a partial vector into the slice s.
export function (x: Uint16s).store_part(s: [uint16]) -> integer {
    x.store(s)
    return min(s.length(), x.len())
}

// Uint16s.string returns a string representation of the vector.
export function (x: Uint16s).string() -> string {
    let mutable parts: [uint16; 8] = ([uint16; 8])::zero()
    {
        let mutable i = 0
        while i < 8 {
            parts[i] = x.get(i)
            i += 1
        }
    }
    return slice_to_string(parts[..])
}

// Uint16s.sub returns the element-wise difference of x and y.
export function (x: Uint16s).sub(y: Uint16s) -> Uint16s {
    let res: Uint16s = any::zero()
    {
        let mutable i = 0
        while i < 8 {
            res.set(i, x.get(i) - y.get(i))
            i += 1
        }
    }
    return res
}

// Uint16s.sub_saturated returns the element-wise saturated difference of x and y.
export function (x: Uint16s).sub_saturated(y: Uint16s) -> Uint16s {
    let res: Uint16s = any::zero()
    {
        let mutable i = 0
        while i < 8 {
            let vx = x.get(i)
            let vy = y.get(i)
            if vx < vy {
                res.set(i, 0)
            } else {
                res.set(i, vx - vy)
            }
            i += 1
        }
    }
    return res
}

// Uint16s.xor returns the bitwise XOR of x and y.
export function (x: Uint16s).xor(y: Uint16s) -> Uint16s {
    return Uint16s { a: x.a ^ y.a, b: x.b ^ y.b }
}

// Uint16s.bits_to_int16 reinterprets the vector bits as an Int16s vector.
export function (x: Uint16s).bits_to_int16() -> Int16s {
    return Int16s { a: x.a, b: x.b }
}

// Uint16s.convert_to_int16 converts the vector elements to int16.
export function (x: Uint16s).convert_to_int16() -> Int16s {
    return Int16s { a: x.a, b: x.b }
}

// Uint16s.reshape_to_uint32s reinterprets the vector bits as a Uint32s vector.
export function (x: Uint16s).reshape_to_uint32s() -> Uint32s {
    return Uint32s { a: x.a, b: x.b }
}

// Uint16s.reshape_to_uint64s reinterprets the vector bits as a Uint64s vector.
export function (x: Uint16s).reshape_to_uint64s() -> Uint64s {
    return Uint64s { a: x.a, b: x.b }
}

// Uint16s.reshape_to_uint8s reinterprets the vector bits as a Uint8s vector.
export function (x: Uint16s).reshape_to_uint8s() -> Uint8s {
    return Uint8s { a: x.a, b: x.b }
}

//go:linkname load_uint32s simd.LoadUint32s
// load_uint32s loads a slice of uint32 into an Uint32s vector.
export function load_uint32s(s: [uint32]) -> Uint32s {
    let mutable a: uint64 = 0
    let mutable b: uint64 = 0
    {
        let mutable i = 0
        while i < 4 {
            let val = s[i] as uint64
            if i < 2 {
                a |= val << (32 * i)
            } else {
                b |= val << (32 * (i - 2))
            }
            i += 1
        }
    }
    return Uint32s { a: a, b: b }
}

//go:linkname load_uint32s_part simd.LoadUint32sPart
// load_uint32s_part loads a partial slice of uint32 into an Uint32s vector.
export function load_uint32s_part(s: [uint32]) -> (Uint32s, integer) {
    let mutable a: uint64 = 0
    let mutable b: uint64 = 0
    let mutable n = s.length()
    if n > 4 {
        n = 4
    }
    {
        let mutable i = 0
        while i < n {
            let val = s[i] as uint64
            if i < 2 {
                a |= val << (32 * i)
            } else {
                b |= val << (32 * (i - 2))
            }
            i += 1
        }
    }
    return (Uint32s { a: a, b: b }, n)
}

function (x: Uint32s).get(i: integer) -> uint32 {
    if i < 2 {
        return (x.a >> (32 * i)) as uint32
    }
    return (x.b >> (32 * (i - 2))) as uint32
}

function (mutable x: &Uint32s).set(i: integer, v: uint32) {
    let val = v as uint64
    if i < 2 {
        let mask = (0xffffffff as uint64) << (32 * i)
        x.a = (x.a & ~mask) | (val << (32 * i))
    } else {
        let mask = (0xffffffff as uint64) << (32 * (i - 2))
        x.b = (x.b & ~mask) | (val << (32 * (i - 2)))
    }
}

// Uint32s.add returns the element-wise sum of x and y.
export function (x: Uint32s).add(y: Uint32s) -> Uint32s {
    let res: Uint32s = any::zero()
    {
        let mutable i = 0
        while i < 4 {
            res.set(i, x.get(i) + y.get(i))
            i += 1
        }
    }
    return res
}

// Uint32s.and returns the bitwise AND of x and y.
export function (x: Uint32s).and(y: Uint32s) -> Uint32s {
    return Uint32s { a: x.a & y.a, b: x.b & y.b }
}

// Uint32s.and_not returns the bitwise AND NOT of x and y.
export function (x: Uint32s).and_not(y: Uint32s) -> Uint32s {
    return Uint32s { a: x.a & ~y.a, b: x.b & ~y.b }
}

// Uint32s.equal returns a mask indicating where x and y are equal.
export function (x: Uint32s).equal(y: Uint32s) -> Mask32s {
    let res: Mask32s = any::zero()
    {
        let mutable i = 0
        while i < 4 {
            if x.get(i) == y.get(i) {
                res.set(i, true)
            }
            i += 1
        }
    }
    return res
}

// Uint32s.greater returns a mask indicating where x is greater than y.
export function (x: Uint32s).greater(y: Uint32s) -> Mask32s {
    let res: Mask32s = any::zero()
    {
        let mutable i = 0
        while i < 4 {
            if x.get(i) > y.get(i) {
                res.set(i, true)
            }
            i += 1
        }
    }
    return res
}

// Uint32s.greater_equal returns a mask indicating where x is greater than or equal to y.
export function (x: Uint32s).greater_equal(y: Uint32s) -> Mask32s {
    let res: Mask32s = any::zero()
    {
        let mutable i = 0
        while i < 4 {
            if x.get(i) >= y.get(i) {
                res.set(i, true)
            }
            i += 1
        }
    }
    return res
}

// Uint32s.less returns a mask indicating where x is less than y.
export function (x: Uint32s).less(y: Uint32s) -> Mask32s {
    let res: Mask32s = any::zero()
    {
        let mutable i = 0
        while i < 4 {
            if x.get(i) < y.get(i) {
                res.set(i, true)
            }
            i += 1
        }
    }
    return res
}

// Uint32s.less_equal returns a mask indicating where x is less than or equal to y.
export function (x: Uint32s).less_equal(y: Uint32s) -> Mask32s {
    let res: Mask32s = any::zero()
    {
        let mutable i = 0
        while i < 4 {
            if x.get(i) <= y.get(i) {
                res.set(i, true)
            }
            i += 1
        }
    }
    return res
}

// Uint32s.not_equal returns a mask indicating where x and y are not equal.
export function (x: Uint32s).not_equal(y: Uint32s) -> Mask32s {
    let res: Mask32s = any::zero()
    {
        let mutable i = 0
        while i < 4 {
            if x.get(i) != y.get(i) {
                res.set(i, true)
            }
            i += 1
        }
    }
    return res
}

// Uint32s.len returns the number of elements in the vector.
export function (x: Uint32s).len() -> integer {
    return 4
}

// Uint32s.masked returns a new vector with elements from x where mask is true, and zero elsewhere.
export function (x: Uint32s).masked(mask: Mask32s) -> Uint32s {
    return Uint32s { a: x.a & mask.a, b: x.b & mask.b }
}

// Uint32s.max returns the element-wise maximum of x and y.
export function (x: Uint32s).max(y: Uint32s) -> Uint32s {
    let res: Uint32s = any::zero()
    {
        let mutable i = 0
        while i < 4 {
            let vx = x.get(i)
            let vy = y.get(i)
            if vx > vy {
                res.set(i, vx)
            } else {
                res.set(i, vy)
            }
            i += 1
        }
    }
    return res
}

// Uint32s.if_else returns a new vector with elements from x where mask is true, and y where mask is false.
export function (x: Uint32s).if_else(mask: Mask32s, y: Uint32s) -> Uint32s {
    return Uint32s { a: (x.a & mask.a) | (y.a & ~mask.a), b: (x.b & mask.b) | (y.b & ~mask.b) }
}

// Uint32s.min returns the element-wise minimum of x and y.
export function (x: Uint32s).min(y: Uint32s) -> Uint32s {
    let res: Uint32s = any::zero()
    {
        let mutable i = 0
        while i < 4 {
            let vx = x.get(i)
            let vy = y.get(i)
            if vx < vy {
                res.set(i, vx)
            } else {
                res.set(i, vy)
            }
            i += 1
        }
    }
    return res
}

// Uint32s.mul returns the element-wise product of x and y.
export function (x: Uint32s).mul(y: Uint32s) -> Uint32s {
    let res: Uint32s = any::zero()
    {
        let mutable i = 0
        while i < 4 {
            res.set(i, x.get(i) * y.get(i))
            i += 1
        }
    }
    return res
}

// Uint32s.not returns the bitwise NOT of x.
export function (x: Uint32s).not() -> Uint32s {
    return Uint32s { a: ~x.a, b: ~x.b }
}

// Uint32s.or returns the bitwise OR of x and y.
export function (x: Uint32s).or(y: Uint32s) -> Uint32s {
    return Uint32s { a: x.a | y.a, b: x.b | y.b }
}

// Uint32s.shift_all_left shifts all elements left by y bits.
export function (x: Uint32s).shift_all_left(y: uint64) -> Uint32s {
    let res: Uint32s = any::zero()
    {
        let mutable i = 0
        while i < 4 {
            res.set(i, x.get(i) << y)
            i += 1
        }
    }
    return res
}

// Uint32s.shift_all_right shifts all elements right by y bits.
export function (x: Uint32s).shift_all_right(y: uint64) -> Uint32s {
    let res: Uint32s = any::zero()
    {
        let mutable i = 0
        while i < 4 {
            res.set(i, x.get(i) >> y)
            i += 1
        }
    }
    return res
}

// Uint32s.rotate_all_left rotates all elements left by dist bits.
export function (x: Uint32s).rotate_all_left(dist: uint64) -> Uint32s {
    let res: Uint32s = any::zero()
    let d = dist & 31
    {
        let mutable i = 0
        while i < 4 {
            let u = x.get(i)
            let r = (u << d) | (u >> ((32 - d) & 31))
            res.set(i, r)
            i += 1
        }
    }
    return res
}

// Uint32s.rotate_all_right rotates all elements right by dist bits.
export function (x: Uint32s).rotate_all_right(dist: uint64) -> Uint32s {
    let res: Uint32s = any::zero()
    let d = dist & 31
    {
        let mutable i = 0
        while i < 4 {
            let u = x.get(i)
            let r = (u >> d) | (u << ((32 - d) & 31))
            res.set(i, r)
            i += 1
        }
    }
    return res
}

// Uint32s.store stores the vector elements into the slice s.
export function (x: Uint32s).store(mutable s: [uint32]) {
    {
        let mutable i = 0
        while i < 4 and i < s.length() {
            s[i] = x.get(i)
            i += 1
        }
    }
}

// Uint32s.store_part stores a partial vector into the slice s.
export function (x: Uint32s).store_part(s: [uint32]) -> integer {
    x.store(s)
    return min(s.length(), x.len())
}

// Uint32s.string returns a string representation of the vector.
export function (x: Uint32s).string() -> string {
    let mutable parts: [uint32; 4] = ([uint32; 4])::zero()
    {
        let mutable i = 0
        while i < 4 {
            parts[i] = x.get(i)
            i += 1
        }
    }
    return slice_to_string(parts[..])
}

// Uint32s.sub returns the element-wise difference of x and y.
export function (x: Uint32s).sub(y: Uint32s) -> Uint32s {
    let res: Uint32s = any::zero()
    {
        let mutable i = 0
        while i < 4 {
            res.set(i, x.get(i) - y.get(i))
            i += 1
        }
    }
    return res
}

// Uint32s.xor returns the bitwise XOR of x and y.
export function (x: Uint32s).xor(y: Uint32s) -> Uint32s {
    return Uint32s { a: x.a ^ y.a, b: x.b ^ y.b }
}

// Uint32s.bits_to_float32 reinterprets the vector bits as a Float32s vector.
export function (x: Uint32s).bits_to_float32() -> Float32s {
    return Float32s { a: x.a, b: x.b }
}

// Uint32s.bits_to_int32 reinterprets the vector bits as an Int32s vector.
export function (x: Uint32s).bits_to_int32() -> Int32s {
    return Int32s { a: x.a, b: x.b }
}

// Uint32s.convert_to_int32 converts the vector elements to int32.
export function (x: Uint32s).convert_to_int32() -> Int32s {
    return Int32s { a: x.a, b: x.b }
}

// Uint32s.reshape_to_uint16s reinterprets the vector bits as a Uint16s vector.
export function (x: Uint32s).reshape_to_uint16s() -> Uint16s {
    return Uint16s { a: x.a, b: x.b }
}

// Uint32s.reshape_to_uint64s reinterprets the vector bits as a Uint64s vector.
export function (x: Uint32s).reshape_to_uint64s() -> Uint64s {
    return Uint64s { a: x.a, b: x.b }
}

// Uint32s.reshape_to_uint8s reinterprets the vector bits as a Uint8s vector.
export function (x: Uint32s).reshape_to_uint8s() -> Uint8s {
    return Uint8s { a: x.a, b: x.b }
}

//go:linkname load_uint64s simd.LoadUint64s
// load_uint64s loads a slice of uint64 into an Uint64s vector.
export function load_uint64s(s: [uint64]) -> Uint64s {
    let mutable a: uint64 = 0
    let mutable b: uint64 = 0
    a = s[0]
    b = s[1]
    return Uint64s { a: a, b: b }
}

//go:linkname load_uint64s_part simd.LoadUint64sPart
// load_uint64s_part loads a partial slice of uint64 into an Uint64s vector.
export function load_uint64s_part(s: [uint64]) -> (Uint64s, integer) {
    let n = s.length()
    let mutable a: uint64 = 0
    let mutable b: uint64 = 0
    if n > 0 {
        a = s[0]
    }
    if n > 1 {
        b = s[1]
    }
    return (Uint64s { a: a, b: b }, n)
}

function (x: Uint64s).get(i: integer) -> uint64 {
    if i == 0 {
        return x.a
    }
    return x.b
}

function (mutable x: &Uint64s).set(i: integer, v: uint64) {
    if i == 0 {
        x.a = v
    } else {
        x.b = v
    }
}

// Uint64s.add returns the element-wise sum of x and y.
export function (x: Uint64s).add(y: Uint64s) -> Uint64s {
    return Uint64s { a: x.a + y.a, b: x.b + y.b }
}

// Uint64s.and returns the bitwise AND of x and y.
export function (x: Uint64s).and(y: Uint64s) -> Uint64s {
    return Uint64s { a: x.a & y.a, b: x.b & y.b }
}

// Uint64s.and_not returns the bitwise AND NOT of x and y.
export function (x: Uint64s).and_not(y: Uint64s) -> Uint64s {
    return Uint64s { a: x.a & ~y.a, b: x.b & ~y.b }
}

// Uint64s.equal returns a mask indicating where x and y are equal.
export function (x: Uint64s).equal(y: Uint64s) -> Mask64s {
    let mutable res: Mask64s = any::zero()
    if x.a == y.a {
        res.a = ~(0 as uint64)
    }
    if x.b == y.b {
        res.b = ~(0 as uint64)
    }
    return res
}

// Uint64s.greater returns a mask indicating where x is greater than y.
export function (x: Uint64s).greater(y: Uint64s) -> Mask64s {
    let res: Mask64s = any::zero()
    {
        let mutable i = 0
        while i < 2 {
            if x.get(i) > y.get(i) {
                res.set(i, true)
            }
            i += 1
        }
    }
    return res
}

// Uint64s.greater_equal returns a mask indicating where x is greater than or equal to y.
export function (x: Uint64s).greater_equal(y: Uint64s) -> Mask64s {
    let res: Mask64s = any::zero()
    {
        let mutable i = 0
        while i < 2 {
            if x.get(i) >= y.get(i) {
                res.set(i, true)
            }
            i += 1
        }
    }
    return res
}

// Uint64s.less returns a mask indicating where x is less than y.
export function (x: Uint64s).less(y: Uint64s) -> Mask64s {
    let res: Mask64s = any::zero()
    {
        let mutable i = 0
        while i < 2 {
            if x.get(i) < y.get(i) {
                res.set(i, true)
            }
            i += 1
        }
    }
    return res
}

// Uint64s.less_equal returns a mask indicating where x is less than or equal to y.
export function (x: Uint64s).less_equal(y: Uint64s) -> Mask64s {
    let res: Mask64s = any::zero()
    {
        let mutable i = 0
        while i < 2 {
            if x.get(i) <= y.get(i) {
                res.set(i, true)
            }
            i += 1
        }
    }
    return res
}

// Uint64s.not_equal returns a mask indicating where x and y are not equal.
export function (x: Uint64s).not_equal(y: Uint64s) -> Mask64s {
    let mutable res: Mask64s = any::zero()
    if x.a != y.a {
        res.a = ~(0 as uint64)
    }
    if x.b != y.b {
        res.b = ~(0 as uint64)
    }
    return res
}

// Uint64s.len returns the number of elements in the vector.
export function (x: Uint64s).len() -> integer {
    return 2
}

// Uint64s.masked returns a new vector with elements from x where mask is true, and zero elsewhere.
export function (x: Uint64s).masked(mask: Mask64s) -> Uint64s {
    return Uint64s { a: x.a & mask.a, b: x.b & mask.b }
}

// Uint64s.if_else returns a new vector with elements from x where mask is true, and y where mask is false.
export function (x: Uint64s).if_else(mask: Mask64s, y: Uint64s) -> Uint64s {
    return Uint64s { a: (x.a & mask.a) | (y.a & ~mask.a), b: (x.b & mask.b) | (y.b & ~mask.b) }
}

// Uint64s.not returns the bitwise NOT of x.
export function (x: Uint64s).not() -> Uint64s {
    return Uint64s { a: ~x.a, b: ~x.b }
}

// Uint64s.or returns the bitwise OR of x and y.
export function (x: Uint64s).or(y: Uint64s) -> Uint64s {
    return Uint64s { a: x.a | y.a, b: x.b | y.b }
}

// Uint64s.shift_all_left shifts all elements left by y bits.
export function (x: Uint64s).shift_all_left(y: uint64) -> Uint64s {
    return Uint64s { a: x.a << y, b: x.b << y }
}

// Uint64s.shift_all_right shifts all elements right by y bits.
export function (x: Uint64s).shift_all_right(y: uint64) -> Uint64s {
    return Uint64s { a: x.a >> y, b: x.b >> y }
}

// Uint64s.rotate_all_left rotates all elements left by dist bits.
export function (x: Uint64s).rotate_all_left(dist: uint64) -> Uint64s {
    let d = dist & 63
    return Uint64s { a: (x.a << d) | (x.a >> ((64 - d) & 63)), b: (x.b << d) | (x.b >> ((64 - d) & 63)) }
}

// Uint64s.rotate_all_right rotates all elements right by dist bits.
export function (x: Uint64s).rotate_all_right(dist: uint64) -> Uint64s {
    let d = dist & 63
    return Uint64s { a: (x.a >> d) | (x.a << ((64 - d) & 63)), b: (x.b >> d) | (x.b << ((64 - d) & 63)) }
}

// Uint64s.store stores the vector elements into the slice s.
export function (x: Uint64s).store(mutable s: [uint64]) {
    if s.length() > 0 {
        s[0] = x.a
    }
    if s.length() > 1 {
        s[1] = x.b
    }
}

// Uint64s.store_part stores a partial vector into the slice s.
export function (x: Uint64s).store_part(s: [uint64]) -> integer {
    x.store(s)
    return min(s.length(), x.len())
}

// Uint64s.string returns a string representation of the vector.
export function (x: Uint64s).string() -> string {
    return slice_to_string([x.a, x.b])
}

// Uint64s.sub returns the element-wise difference of x and y.
export function (x: Uint64s).sub(y: Uint64s) -> Uint64s {
    return Uint64s { a: x.a - y.a, b: x.b - y.b }
}

// Uint64s.xor returns the bitwise XOR of x and y.
export function (x: Uint64s).xor(y: Uint64s) -> Uint64s {
    return Uint64s { a: x.a ^ y.a, b: x.b ^ y.b }
}

// Uint64s.bits_to_float64 reinterprets the vector bits as a Float64s vector.
export function (x: Uint64s).bits_to_float64() -> Float64s {
    return Float64s { a: x.a, b: x.b }
}

// Uint64s.bits_to_int64 reinterprets the vector bits as an Int64s vector.
export function (x: Uint64s).bits_to_int64() -> Int64s {
    return Int64s { a: x.a, b: x.b }
}

// Uint64s.convert_to_int64 converts the vector elements to int64.
export function (x: Uint64s).convert_to_int64() -> Int64s {
    return Int64s { a: x.a, b: x.b }
}

// Uint64s.reshape_to_uint16s reinterprets the vector bits as a Uint16s vector.
export function (x: Uint64s).reshape_to_uint16s() -> Uint16s {
    return Uint16s { a: x.a, b: x.b }
}

// Uint64s.reshape_to_uint32s reinterprets the vector bits as a Uint32s vector.
export function (x: Uint64s).reshape_to_uint32s() -> Uint32s {
    return Uint32s { a: x.a, b: x.b }
}

// Uint64s.reshape_to_uint8s reinterprets the vector bits as a Uint8s vector.
export function (x: Uint64s).reshape_to_uint8s() -> Uint8s {
    return Uint8s { a: x.a, b: x.b }
}

//go:linkname load_float32s simd.LoadFloat32s
// load_float32s loads a slice of float32 into an Float32s vector.
export function load_float32s(s: [float32]) -> Float32s {
    let mutable a: uint64 = 0
    let mutable b: uint64 = 0
    {
        let mutable i = 0
        while i < 4 {
            let val = math::float32bits(s[i]) as uint64
            if i < 2 {
                a |= val << (32 * i)
            } else {
                b |= val << (32 * (i - 2))
            }
            i += 1
        }
    }
    return Float32s { a: a, b: b }
}

//go:linkname load_float32s_part simd.LoadFloat32sPart
// load_float32s_part loads a partial slice of float32 into an Float32s vector.
export function load_float32s_part(s: [float32]) -> (Float32s, integer) {
    let mutable a: uint64 = 0
    let mutable b: uint64 = 0
    let mutable n = s.length()
    if n > 4 {
        n = 4
    }
    {
        let mutable i = 0
        while i < n {
            let val = math::float32bits(s[i]) as uint64
            if i < 2 {
                a |= val << (32 * i)
            } else {
                b |= val << (32 * (i - 2))
            }
            i += 1
        }
    }
    return (Float32s { a: a, b: b }, n)
}

function (x: Float32s).get(i: integer) -> float32 {
    if i < 2 {
        return math::float32frombits((x.a >> (32 * i)) as uint32)
    }
    return math::float32frombits((x.b >> (32 * (i - 2))) as uint32)
}

function (mutable x: &Float32s).set(i: integer, v: float32) {
    let val = math::float32bits(v) as uint64
    if i < 2 {
        let mask = (0xffffffff as uint64) << (32 * i)
        x.a = (x.a & ~mask) | (val << (32 * i))
    } else {
        let mask = (0xffffffff as uint64) << (32 * (i - 2))
        x.b = (x.b & ~mask) | (val << (32 * (i - 2)))
    }
}

// Float32s.abs returns the element-wise absolute value of x.
export function (x: Float32s).abs() -> Float32s {
    let res: Float32s = any::zero()
    {
        let mutable i = 0
        while i < 4 {
            let v = x.get(i)
            if v < 0 {
                res.set(i, -v)
            } else {
                res.set(i, v)
            }
            i += 1
        }
    }
    return res
}

// Float32s.add returns the element-wise sum of x and y.
export function (x: Float32s).add(y: Float32s) -> Float32s {
    let res: Float32s = any::zero()
    res.set(0, x.get(0) + y.get(0))
    res.set(1, x.get(1) + y.get(1))
    res.set(2, x.get(2) + y.get(2))
    res.set(3, x.get(3) + y.get(3))
    return res
}

// Float32s.convert_to_int32 converts the vector elements to int32.
export function (x: Float32s).convert_to_int32() -> Int32s {
    let res: Int32s = any::zero()
    {
        let mutable i = 0
        while i < 4 {
            res.set(i, x.get(i) as int32)
            i += 1
        }
    }
    return res
}

// Float32s.div returns the element-wise quotient of x and y.
export function (x: Float32s).div(y: Float32s) -> Float32s {
    let res: Float32s = any::zero()
    {
        let mutable i = 0
        while i < 4 {
            res.set(i, x.get(i) / y.get(i))
            i += 1
        }
    }
    return res
}

// Float32s.equal returns a mask indicating where x and y are equal.
export function (x: Float32s).equal(y: Float32s) -> Mask32s {
    let res: Mask32s = any::zero()
    {
        let mutable i = 0
        while i < 4 {
            if x.get(i) == y.get(i) {
                res.set(i, true)
            }
            i += 1
        }
    }
    return res
}

// Float32s.greater returns a mask indicating where x is greater than y.
export function (x: Float32s).greater(y: Float32s) -> Mask32s {
    let res: Mask32s = any::zero()
    {
        let mutable i = 0
        while i < 4 {
            if x.get(i) > y.get(i) {
                res.set(i, true)
            }
            i += 1
        }
    }
    return res
}

// Float32s.greater_equal returns a mask indicating where x is greater than or equal to y.
export function (x: Float32s).greater_equal(y: Float32s) -> Mask32s {
    let res: Mask32s = any::zero()
    {
        let mutable i = 0
        while i < 4 {
            if x.get(i) >= y.get(i) {
                res.set(i, true)
            }
            i += 1
        }
    }
    return res
}

// Float32s.len returns the number of elements in the vector.
export function (x: Float32s).len() -> integer {
    return 4
}

// Float32s.less returns a mask indicating where x is less than y.
export function (x: Float32s).less(y: Float32s) -> Mask32s {
    let res: Mask32s = any::zero()
    {
        let mutable i = 0
        while i < 4 {
            if x.get(i) < y.get(i) {
                res.set(i, true)
            }
            i += 1
        }
    }
    return res
}

// Float32s.less_equal returns a mask indicating where x is less than or equal to y.
export function (x: Float32s).less_equal(y: Float32s) -> Mask32s {
    let res: Mask32s = any::zero()
    {
        let mutable i = 0
        while i < 4 {
            if x.get(i) <= y.get(i) {
                res.set(i, true)
            }
            i += 1
        }
    }
    return res
}

// Float32s.masked returns a new vector with elements from x where mask is true, and zero elsewhere.
export function (x: Float32s).masked(mask: Mask32s) -> Float32s {
    return Float32s { a: x.a & mask.a, b: x.b & mask.b }
}

// Float32s.max returns the element-wise maximum of x and y.
export function (x: Float32s).max(y: Float32s) -> Float32s {
    let res: Float32s = any::zero()
    {
        let mutable i = 0
        while i < 4 {
            let vx = x.get(i)
            let vy = y.get(i)
            if vx > vy {
                res.set(i, vx)
            } else {
                res.set(i, vy)
            }
            i += 1
        }
    }
    return res
}

// Float32s.if_else returns a new vector with elements from x where mask is true, and y where mask is false.
export function (x: Float32s).if_else(mask: Mask32s, y: Float32s) -> Float32s {
    return Float32s { a: (x.a & mask.a) | (y.a & ~mask.a), b: (x.b & mask.b) | (y.b & ~mask.b) }
}

// Float32s.min returns the element-wise minimum of x and y.
export function (x: Float32s).min(y: Float32s) -> Float32s {
    let res: Float32s = any::zero()
    {
        let mutable i = 0
        while i < 4 {
            let vx = x.get(i)
            let vy = y.get(i)
            if vx < vy {
                res.set(i, vx)
            } else {
                res.set(i, vy)
            }
            i += 1
        }
    }
    return res
}

// Float32s.mul returns the element-wise product of x and y.
export function (x: Float32s).mul(y: Float32s) -> Float32s {
    let res: Float32s = any::zero()
    res.set(0, x.get(0) * y.get(0))
    res.set(1, x.get(1) * y.get(1))
    res.set(2, x.get(2) * y.get(2))
    res.set(3, x.get(3) * y.get(3))
    return res
}

// Float32s.mul_add returns x * y + z element-wise.
export function (x: Float32s).mul_add(y: Float32s, z: Float32s) -> Float32s {
    let res: Float32s = any::zero()
    res.set(0, x.get(0) * y.get(0) + z.get(0))
    res.set(1, x.get(1) * y.get(1) + z.get(1))
    res.set(2, x.get(2) * y.get(2) + z.get(2))
    res.set(3, x.get(3) * y.get(3) + z.get(3))
    return res
}

// Float32s.neg returns the element-wise negation of x.
export function (x: Float32s).neg() -> Float32s {
    let res: Float32s = any::zero()
    {
        let mutable i = 0
        while i < 4 {
            res.set(i, -x.get(i))
            i += 1
        }
    }
    return res
}

// Float32s.not_equal returns a mask indicating where x and y are not equal.
export function (x: Float32s).not_equal(y: Float32s) -> Mask32s {
    let res: Mask32s = any::zero()
    {
        let mutable i = 0
        while i < 4 {
            if x.get(i) != y.get(i) {
                res.set(i, true)
            }
            i += 1
        }
    }
    return res
}

// Float32s.sqrt returns the element-wise square root of x.
export function (x: Float32s).sqrt() -> Float32s {
    let res: Float32s = any::zero()
    {
        let mutable i = 0
        while i < 4 {
            res.set(i, math::sqrt(x.get(i) as float) as float32)
            i += 1
        }
    }
    return res
}

// Float32s.store stores the vector elements into the slice s.
export function (x: Float32s).store(mutable s: [float32]) {
    {
        let mutable i = 0
        while i < 4 and i < s.length() {
            s[i] = x.get(i)
            i += 1
        }
    }
}

// Float32s.store_part stores a partial vector into the slice s.
export function (x: Float32s).store_part(s: [float32]) -> integer {
    x.store(s)
    return min(s.length(), x.len())
}

// Float32s.string returns a string representation of the vector.
export function (x: Float32s).string() -> string {
    let mutable parts: [float32; 4] = ([float32; 4])::zero()
    {
        let mutable i = 0
        while i < 4 {
            parts[i] = x.get(i)
            i += 1
        }
    }
    return slice_to_string(parts[..])
}

// Float32s.sub returns the element-wise difference of x and y.
export function (x: Float32s).sub(y: Float32s) -> Float32s {
    let res: Float32s = any::zero()
    {
        let mutable i = 0
        while i < 4 {
            res.set(i, x.get(i) - y.get(i))
            i += 1
        }
    }
    return res
}

// Float32s.to_bits reinterprets the vector bits as a Uint32s vector.
export function (x: Float32s).to_bits() -> Uint32s {
    return Uint32s { a: x.a, b: x.b }
}

//go:linkname load_float64s simd.LoadFloat64s
// load_float64s loads a slice of float64 into an Float64s vector.
export function load_float64s(s: [float]) -> Float64s {
    let mutable a: uint64 = 0
    let mutable b: uint64 = 0
    a = math::float64bits(s[0])
    b = math::float64bits(s[1])
    return Float64s { a: a, b: b }
}

//go:linkname load_float64s_part simd.LoadFloat64sPart
// load_float64s_part loads a partial slice of float64 into an Float64s vector.
export function load_float64s_part(s: [float]) -> (Float64s, integer) {
    let n = s.length()
    let mutable a: uint64 = 0
    let mutable b: uint64 = 0
    if n > 0 {
        a = math::float64bits(s[0])
    }
    if n > 1 {
        b = math::float64bits(s[1])
    }
    return (Float64s { a: a, b: b }, n)
}

function (x: Float64s).get(i: integer) -> float {
    if i == 0 {
        return math::float64frombits(x.a)
    }
    return math::float64frombits(x.b)
}

function (mutable x: &Float64s).set(i: integer, v: float) {
    if i == 0 {
        x.a = math::float64bits(v)
    } else {
        x.b = math::float64bits(v)
    }
}

// Float64s.abs returns the element-wise absolute value of x.
export function (x: Float64s).abs() -> Float64s {
    let res: Float64s = any::zero()
    {
        let mutable i = 0
        while i < 4 {
            let v = x.get(i)
            if v < 0 {
                res.set(i, -v)
            } else {
                res.set(i, v)
            }
            i += 1
        }
    }
    return res
}

// Float64s.add returns the element-wise sum of x and y.
export function (x: Float64s).add(y: Float64s) -> Float64s {
    let res: Float64s = any::zero()
    res.set(0, x.get(0) + y.get(0))
    res.set(1, x.get(1) + y.get(1))
    return res
}

// Float64s.div returns the element-wise quotient of x and y.
export function (x: Float64s).div(y: Float64s) -> Float64s {
    let res: Float64s = any::zero()
    res.set(0, x.get(0) / y.get(0))
    res.set(1, x.get(1) / y.get(1))
    return res
}

// Float64s.equal returns a mask indicating where x and y are equal.
export function (x: Float64s).equal(y: Float64s) -> Mask64s {
    let mutable res: Mask64s = any::zero()
    if x.get(0) == y.get(0) {
        res.a = ~(0 as uint64)
    }
    if x.get(1) == y.get(1) {
        res.b = ~(0 as uint64)
    }
    return res
}

// Float64s.greater returns a mask indicating where x is greater than y.
export function (x: Float64s).greater(y: Float64s) -> Mask64s {
    let mutable res: Mask64s = any::zero()
    if x.get(0) > y.get(0) {
        res.a = ~(0 as uint64)
    }
    if x.get(1) > y.get(1) {
        res.b = ~(0 as uint64)
    }
    return res
}

// Float64s.greater_equal returns a mask indicating where x is greater than or equal to y.
export function (x: Float64s).greater_equal(y: Float64s) -> Mask64s {
    let mutable res: Mask64s = any::zero()
    if x.get(0) >= y.get(0) {
        res.a = ~(0 as uint64)
    }
    if x.get(1) >= y.get(1) {
        res.b = ~(0 as uint64)
    }
    return res
}

// Float64s.len returns the number of elements in the vector.
export function (x: Float64s).len() -> integer {
    return 2
}

// Float64s.less returns a mask indicating where x is less than y.
export function (x: Float64s).less(y: Float64s) -> Mask64s {
    let mutable res: Mask64s = any::zero()
    if x.get(0) < y.get(0) {
        res.a = ~(0 as uint64)
    }
    if x.get(1) < y.get(1) {
        res.b = ~(0 as uint64)
    }
    return res
}

// Float64s.less_equal returns a mask indicating where x is less than or equal to y.
export function (x: Float64s).less_equal(y: Float64s) -> Mask64s {
    let mutable res: Mask64s = any::zero()
    if x.get(0) <= y.get(0) {
        res.a = ~(0 as uint64)
    }
    if x.get(1) <= y.get(1) {
        res.b = ~(0 as uint64)
    }
    return res
}

// Float64s.masked returns a new vector with elements from x where mask is true, and zero elsewhere.
export function (x: Float64s).masked(mask: Mask64s) -> Float64s {
    return Float64s { a: x.a & mask.a, b: x.b & mask.b }
}

// Float64s.max returns the element-wise maximum of x and y.
export function (x: Float64s).max(y: Float64s) -> Float64s {
    let res: Float64s = any::zero()
    let mutable vx = x.get(0)
    let mutable vy = y.get(0)
    if vx > vy {
        res.set(0, vx)
    } else {
        res.set(0, vy)
    }
    vx = x.get(1)
    vy = y.get(1)
    if vx > vy {
        res.set(1, vx)
    } else {
        res.set(1, vy)
    }
    return res
}

// Float64s.if_else returns a new vector with elements from x where mask is true, and y where mask is false.
export function (x: Float64s).if_else(mask: Mask64s, y: Float64s) -> Float64s {
    return Float64s { a: (x.a & mask.a) | (y.a & ~mask.a), b: (x.b & mask.b) | (y.b & ~mask.b) }
}

// Float64s.min returns the element-wise minimum of x and y.
export function (x: Float64s).min(y: Float64s) -> Float64s {
    let res: Float64s = any::zero()
    let mutable vx = x.get(0)
    let mutable vy = y.get(0)
    if vx < vy {
        res.set(0, vx)
    } else {
        res.set(0, vy)
    }
    vx = x.get(1)
    vy = y.get(1)
    if vx < vy {
        res.set(1, vx)
    } else {
        res.set(1, vy)
    }
    return res
}

// Float64s.mul returns the element-wise product of x and y.
export function (x: Float64s).mul(y: Float64s) -> Float64s {
    let res: Float64s = any::zero()
    res.set(0, x.get(0) * y.get(0))
    res.set(1, x.get(1) * y.get(1))
    return res
}

// Float64s.mul_add returns x * y + z element-wise.
export function (x: Float64s).mul_add(y: Float64s, z: Float64s) -> Float64s {
    let res: Float64s = any::zero()
    res.set(0, x.get(0) * y.get(0) + z.get(0))
    res.set(1, x.get(1) * y.get(1) + z.get(1))
    return res
}

// Float64s.neg returns the element-wise negation of x.
export function (x: Float64s).neg() -> Float64s {
    let res: Float64s = any::zero()
    {
        let mutable i = 0
        while i < 4 {
            res.set(i, -x.get(i))
            i += 1
        }
    }
    return res
}

// Float64s.not_equal returns a mask indicating where x and y are not equal.
export function (x: Float64s).not_equal(y: Float64s) -> Mask64s {
    let mutable res: Mask64s = any::zero()
    if x.get(0) != y.get(0) {
        res.a = ~(0 as uint64)
    }
    if x.get(1) != y.get(1) {
        res.b = ~(0 as uint64)
    }
    return res
}

// Float64s.sqrt returns the element-wise square root of x.
export function (x: Float64s).sqrt() -> Float64s {
    let res: Float64s = any::zero()
    res.set(0, math::sqrt(x.get(0)))
    res.set(1, math::sqrt(x.get(1)))
    return res
}

// Float64s.store stores the vector elements into the slice s.
export function (x: Float64s).store(mutable s: [float]) {
    if s.length() > 0 {
        s[0] = x.get(0)
    }
    if s.length() > 1 {
        s[1] = x.get(1)
    }
}

// Float64s.store_part stores a partial vector into the slice s.
export function (x: Float64s).store_part(s: [float]) -> integer {
    x.store(s)
    return min(s.length(), x.len())
}

// Float64s.string returns a string representation of the vector.
export function (x: Float64s).string() -> string {
    return slice_to_string([x.get(0), x.get(1)])
}

// Float64s.sub returns the element-wise difference of x and y.
export function (x: Float64s).sub(y: Float64s) -> Float64s {
    let res: Float64s = any::zero()
    res.set(0, x.get(0) - y.get(0))
    res.set(1, x.get(1) - y.get(1))
    return res
}

// Float64s.to_bits reinterprets the vector bits as a Uint64s vector.
export function (x: Float64s).to_bits() -> Uint64s {
    return Uint64s { a: x.a, b: x.b }
}

function (mutable x: &Mask8s).set(i: integer, v: boolean) {
    if v {
        if i < 8 {
            let mask = (0xff as uint64) << (8 * i)
            x.a |= mask
        } else {
            let mask = (0xff as uint64) << (8 * (i - 8))
            x.b |= mask
        }
    }
}

// Mask8s.and returns the bitwise AND of x and y.
export function (x: Mask8s).and(y: Mask8s) -> Mask8s {
    return Mask8s { a: x.a & y.a, b: x.b & y.b }
}

// Mask8s.or returns the bitwise OR of x and y.
export function (x: Mask8s).or(y: Mask8s) -> Mask8s {
    return Mask8s { a: x.a | y.a, b: x.b | y.b }
}

// Mask8s.string returns a string representation of the vector.
export function (x: Mask8s).string() -> string {
    let s: [int8; 16] = ([int8; 16])::zero()
    x.to_int8s().neg().store(s[..])
    return slice_to_string(s[..])
}

// Mask8s.to_int8s converts the mask to an Int8s vector.
export function (x: Mask8s).to_int8s() -> Int8s {
    return Int8s { a: x.a, b: x.b }
}

function (mutable x: &Mask16s).set(i: integer, v: boolean) {
    if v {
        if i < 4 {
            let mask = (0xffff as uint64) << (16 * i)
            x.a |= mask
        } else {
            let mask = (0xffff as uint64) << (16 * (i - 4))
            x.b |= mask
        }
    }
}

// Mask16s.and returns the bitwise AND of x and y.
export function (x: Mask16s).and(y: Mask16s) -> Mask16s {
    return Mask16s { a: x.a & y.a, b: x.b & y.b }
}

// Mask16s.or returns the bitwise OR of x and y.
export function (x: Mask16s).or(y: Mask16s) -> Mask16s {
    return Mask16s { a: x.a | y.a, b: x.b | y.b }
}

// Mask16s.string returns a string representation of the vector.
export function (x: Mask16s).string() -> string {
    let s: [int16; 8] = ([int16; 8])::zero()
    x.to_int16s().neg().store(s[..])
    return slice_to_string(s[..])
}

// Mask16s.to_int16s converts the mask to an Int16s vector.
export function (x: Mask16s).to_int16s() -> Int16s {
    return Int16s { a: x.a, b: x.b }
}

function (mutable x: &Mask32s).set(i: integer, v: boolean) {
    if v {
        if i < 2 {
            let mask = (0xffffffff as uint64) << (32 * i)
            x.a |= mask
        } else {
            let mask = (0xffffffff as uint64) << (32 * (i - 2))
            x.b |= mask
        }
    }
}

// Mask32s.and returns the bitwise AND of x and y.
export function (x: Mask32s).and(y: Mask32s) -> Mask32s {
    return Mask32s { a: x.a & y.a, b: x.b & y.b }
}

// Mask32s.or returns the bitwise OR of x and y.
export function (x: Mask32s).or(y: Mask32s) -> Mask32s {
    return Mask32s { a: x.a | y.a, b: x.b | y.b }
}

// Mask32s.string returns a string representation of the vector.
export function (x: Mask32s).string() -> string {
    let s: [int32; 4] = ([int32; 4])::zero()
    x.to_int32s().neg().store(s[..])
    return slice_to_string(s[..])
}

// Mask32s.to_int32s converts the mask to an Int32s vector.
export function (x: Mask32s).to_int32s() -> Int32s {
    return Int32s { a: x.a, b: x.b }
}

function (mutable x: &Mask64s).set(i: integer, v: boolean) {
    if v {
        if i == 0 {
            x.a = ~(0 as uint64)
        } else {
            x.b = ~(0 as uint64)
        }
    }
}

// Mask64s.and returns the bitwise AND of x and y.
export function (x: Mask64s).and(y: Mask64s) -> Mask64s {
    return Mask64s { a: x.a & y.a, b: x.b & y.b }
}

// Mask64s.or returns the bitwise OR of x and y.
export function (x: Mask64s).or(y: Mask64s) -> Mask64s {
    return Mask64s { a: x.a | y.a, b: x.b | y.b }
}

// Mask64s.string returns a string representation of the vector.
export function (x: Mask64s).string() -> string {
    let s: [int64; 2] = ([int64; 2])::zero()
    x.to_int64s().neg().store(s[..])
    return slice_to_string(s[..])
}

// Mask64s.to_int64s converts the mask to an Int64s vector.
export function (x: Mask64s).to_int64s() -> Int64s {
    return Int64s { a: x.a, b: x.b }
}

//go:linkname new_t simd.newT
function new_t(lo: uint64, hi: uint64) -> Uint64s {
    return Uint64s { a: lo, b: hi }
}

// Uint64s.mwl returns the 128-bit product of the lower halves of x and y
function (x: Uint64s).mwl(y: Uint64s) -> Uint64s {
    let (hi, lo) = bits::mul64(x.a, y.a)
    return Uint64s { a: lo, b: hi }
}

// For mK, bits J such that J mod 5 == K are set
let m0 = new_t(0x1084210842108421, 0x2108421084210842)

let m1 = new_t(0x2108421084210842, 0x4210842108421084)

let m2 = new_t(0x4210842108421084, 0x8421084210842108)

let m3 = new_t(0x8421084210842108, 0x0842108421084210)

let m4 = new_t(0x0842108421084210, 0x1084210842108421)

function (x: Uint64s).clmul(y: Uint64s) -> Uint64s {
    let x0 = x.and(m0)
    let x1 = x.and(m1)
    let x2 = x.and(m2)
    let x3 = x.and(m3)
    let x4 = x.and(m4)
    let y0 = y.and(m0)
    let y1 = y.and(m1)
    let y2 = y.and(m2)
    let y3 = y.and(m3)
    let y4 = y.and(m4)
    let mutable z = x0.mwl(y0).xor(x1.mwl(y4)).xor(x4.mwl(y1)).xor(x2.mwl(y3)).xor(x3.mwl(y2)).and(m0)
    z = x3.mwl(y3).xor(x2.mwl(y4)).xor(x4.mwl(y2)).xor(x0.mwl(y1)).xor(x1.mwl(y0)).and(m1).or(z)
    z = x1.mwl(y1).xor(x3.mwl(y4)).xor(x4.mwl(y3)).xor(x0.mwl(y2)).xor(x2.mwl(y0)).and(m2).or(z)
    z = x4.mwl(y4).xor(x0.mwl(y3)).xor(x3.mwl(y0)).xor(x1.mwl(y2)).xor(x2.mwl(y1)).and(m3).or(z)
    z = x2.mwl(y2).xor(x0.mwl(y4)).xor(x4.mwl(y0)).xor(x1.mwl(y3)).xor(x3.mwl(y1)).and(m4).or(z)
    return z
}

// Uint64s.carryless_multiply_even computes the carryless
// multiplications of selected even halves of the elements of x and y.
// The result fills the 128 bits of each even-odd pair.
// A carryless multiplication uses bitwise XOR instead of
// add-with-carry, for example (in base two):
// 11 * 11 = 11 * (10 ^ 1) = (11 * 10) ^ (11 * 1) = 110 ^ 11 = 101
// This also models multiplication of polynomials with coefficients
// from GF(2) -- 11 * 11 models (x+1)*(x+1) = x**2 + (1^1)x + 1 =
// x**2 + 0x + 1 = x**2 + 1 modeled by 101.  (Note that "+" adds
// polynomial terms, but coefficients "add" with XOR.)
export function (x: Uint64s).carryless_multiply_even(y: Uint64s) -> Uint64s {
    return x.clmul(y)
}

// Uint64s.carryless_multiply_odd computes the carryless
// multiplications of selected odd halves of the elements of x and y.
// The result fills the 128 bits of each even-odd pair.
// A carryless multiplication uses bitwise XOR instead of
// add-with-carry, for example (in base two):
// 11 * 11 = 11 * (10 ^ 1) = (11 * 10) ^ (11 * 1) = 110 ^ 11 = 101
// This also models multiplication of polynomials with coefficients
// from GF(2) -- 11 * 11 models (x+1)*(x+1) = x**2 + (1^1)x + 1 =
// x**2 + 0x + 1 = x**2 + 1 modeled by 101.  (Note that "+" adds
// polynomial terms, but coefficients "add" with XOR.)
export function (mutable x: Uint64s).carryless_multiply_odd(mutable y: Uint64s) -> Uint64s {
    x.a = x.b
    y.a = y.b
    return x.clmul(y)
}

const BY8 = 0x0101010101010101

const BY16 = 0x0001000100010001

//go:linkname broadcast_int8s simd.BroadcastInt8s
// BroadcastInt8 fills the elements of a slice with its argument value.
export function broadcast_int8s(x: int8) -> Int8s {
    let v = (255 & (x as uint64)) * BY8
    return Int8s { a: v, b: v }
}

//go:linkname broadcast_int16s simd.BroadcastInt16s
// BroadcastInt16 fills the elements of a slice with its argument value.
export function broadcast_int16s(x: int16) -> Int16s {
    let v = (65535 & (x as uint64)) * BY16
    return Int16s { a: v, b: v }
}

//go:linkname broadcast_int32s simd.BroadcastInt32s
// BroadcastInt32 fills the elements of a slice with its argument value.
export function broadcast_int32s(x: int32) -> Int32s {
    let mutable v = (x as uint64) & 0xffffffff
    v = (v << 32) | v
    return Int32s { a: v, b: v }
}

//go:linkname broadcast_int64s simd.BroadcastInt64s
// BroadcastInt64 fills the elements of a slice with its argument value.
export function broadcast_int64s(x: int64) -> Int64s {
    let v = x as uint64
    return Int64s { a: v, b: v }
}

//go:linkname broadcast_uint8s simd.BroadcastUint8s
// BroadcastUint8 fills the elements of a slice with its argument value.
export function broadcast_uint8s(x: uint8) -> Uint8s {
    let v = (x as uint64) * BY8
    return Uint8s { a: v, b: v }
}

//go:linkname broadcast_uint16s simd.BroadcastUint16s
// BroadcastUint16 fills the elements of a slice with its argument value.
export function broadcast_uint16s(x: uint16) -> Uint16s {
    let v = (x as uint64) * BY16
    return Uint16s { a: v, b: v }
}

//go:linkname broadcast_uint32s simd.BroadcastUint32s
// BroadcastUint32 fills the elements of a slice with its argument value.
export function broadcast_uint32s(x: uint32) -> Uint32s {
    let mutable v = x as uint64
    v = (v << 32) | v
    return Uint32s { a: v, b: v }
}

//go:linkname broadcast_uint64s simd.BroadcastUint64s
// BroadcastUint64 fills the elements of a slice with its argument value.
export function broadcast_uint64s(x: uint64) -> Uint64s {
    return Uint64s { a: x, b: x }
}

//go:linkname broadcast_float32s simd.BroadcastFloat32s
// BroadcastFloat32 fills the elements of a slice with its argument value.
export function broadcast_float32s(x: float32) -> Float32s {
    let mutable v = math::float32bits(x) as uint64
    v = (v << 32) | v
    return Float32s { a: v, b: v }
}

//go:linkname broadcast_float64s simd.BroadcastFloat64s
// BroadcastFloat64 fills the elements of a slice with its argument value.
export function broadcast_float64s(x: float) -> Float64s {
    let v = math::float64bits(x)
    return Float64s { a: v, b: v }
}
