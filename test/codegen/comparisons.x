// asmcheck
// Copyright 2018 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.1 — test/codegen/comparisons.x
module codegen

import cmp
import unsafe

export function compare_string1(s: string) -> boolean {
    return s == "xx"
}

export function compare_string2(s: string) -> boolean {
    return s == "xxxx"
}

export function compare_string3(s: string) -> boolean {
    return s == "xxxxxxxx"
}

export function compare_array1(a: [byte; 2], b: [byte; 2]) -> boolean {
    return a == b
}

export function compare_array2(a: [uint16; 3], b: [uint16; 3]) -> boolean {
    return a == b
}

export function compare_array3(a: [int16; 3], b: [int16; 3]) -> boolean {
    return a == b
}

export function compare_array4(a: [int8; 12], b: [int8; 12]) -> boolean {
    return a == b
}

export function compare_array5(a: [byte; 15], b: [byte; 15]) -> boolean {
    return a == b
}

// This was a TODO in mapaccess1_faststr
export function compare_array6(a: unsafe::Pointer, b: unsafe::Pointer) -> boolean {
    return *(a as &[byte; 4]) != *(b as &[byte; 4])
}

export struct T1 {
    a: [byte; 8],
}

export function compare_struct1(s1: T1, s2: T1) -> boolean {
    return s1 == s2
}

export struct T2 {
    a: [byte; 16],
}

export function compare_struct2(s1: T2, s2: T2) -> boolean {
    return s1 == s2
}

export struct T3 {
    a: [byte; 24],
}

export function compare_struct3(s1: T3, s2: T3) -> boolean {
    return s1 == s2
}

export struct T4 {
    a: [byte; 32],
}

export function compare_struct4(s1: T4, s2: T4) -> boolean {
    return s1 == s2
}

let mutable r: boolean

export function cmp_fold(x: uint32) {
    r = x > 4
}

export function cmp_mem1(p: integer, q: &integer) -> boolean {
    return p < *q
}

export function cmp_mem2(p: &integer, q: integer) -> boolean {
    return *p < q
}

export function cmp_mem3(p: &integer) -> boolean {
    return *p < 7
}

export function cmp_mem4(p: &integer) -> boolean {
    return 7 < *p
}

export function cmp_mem5(mutable p: &&integer) {
    *p = nil
}

export function cmp_mem6(a: [integer]) -> integer {
    if a[1] > a[2] {
        return 1
    } else {
        return 2
    }
}

export function cmp_zero1(a: int32, mutable ptr: &integer) {
    if a < 0 {
        *ptr = 0
    }
}

export function cmp_zero2(a: int64, mutable ptr: &integer) {
    if a < 0 {
        *ptr = 0
    }
}

export function cmp_zero3(a: int32, mutable ptr: &integer) {
    if a >= 0 {
        *ptr = 0
    }
}

export function cmp_zero4(a: int64, mutable ptr: &integer) {
    if a >= 0 {
        *ptr = 0
    }
}

export function cmp_to_zero(a: int32, b: int32, d: int32, e: int64, f: int64, de_opt_c0: boolean, de_opt_c1: boolean) -> int32 {
    let c0 = a & b < 0
    let c1 = a + b < 0
    let c2 = a ^ b < 0
    let c3 = e & f < 0
    let c4 = e + f < 0
    let c5 = b + d == 0
    let c6 = a & d >= 0
    let c7 = e & (f << 3) < 0
    let c8 = e + (f << 3) < 0
    let c9 = e & -19 < 0
    if c0 {
        return 1
    } else if c1 {
        return 2
    } else if c2 {
        return 3
    } else if c3 {
        return 4
    } else if c4 {
        return 5
    } else if c5 {
        return 6
    } else if c6 {
        return 7
    } else if c7 {
        return 9
    } else if c8 {
        return 10
    } else if c9 {
        return 11
    } else if de_opt_c0 {
        return b + d
    } else if de_opt_c1 {
        return a & d
    } else {
        return 0
    }
}

export function cmp_logical_to_zero(a: uint32, b: uint32, c: uint32, d: uint64, e: uint64, f: uint64, g: uint64) -> uint64 {
    if a & 63 == 0 {
        return 1
    }
    if d & 255 == 0 {
        return 1
    }
    if d & e == 0 {
        return 1
    }
    if f | g == 0 {
        return 1
    }
    if e ^ d == 0 {
        return 1
    }
    return 0
}

// var + const
// 'x-const' might be canonicalized to 'x+(-const)', so we check both
// CMN and CMP for subtraction expressions to make the pattern robust.
export function cmp_to_zero_ex1(a: int64, e: int32) -> integer {
    if a + 3 < 0 {
        return 1
    }
    if a + 5 <= 0 {
        return 1
    }
    if a + 13 >= 0 {
        return 2
    }
    if a - 7 < 0 {
        return 3
    }
    if a - 11 >= 0 {
        return 4
    }
    if a - 19 > 0 {
        return 4
    }
    if e + 3 < 0 {
        return 5
    }
    if e + 13 >= 0 {
        return 6
    }
    if e - 7 < 0 {
        return 7
    }
    if e - 11 >= 0 {
        return 8
    }
    return 0
}

// var + var
// TODO: optimize 'var - var'
export function cmp_to_zero_ex2(a: int64, b: int64, c: int64, e: int32, f: int32, g: int32) -> integer {
    if a + b < 0 {
        return 1
    }
    if a + c <= 0 {
        return 1
    }
    if b + c >= 0 {
        return 2
    }
    if e + f < 0 {
        return 5
    }
    if f + g >= 0 {
        return 6
    }
    return 0
}

// var + var*var
export function cmp_to_zero_ex3(a: int64, b: int64, c: int64, d: int64, e: int32, f: int32, g: int32, h: int32) -> integer {
    if a + b * c < 0 {
        return 1
    }
    if b + c * d >= 0 {
        return 2
    }
    if e + f * g > 0 {
        return 5
    }
    if f + g * h <= 0 {
        return 6
    }
    return 0
}

// var - var*var
export function cmp_to_zero_ex4(a: int64, b: int64, c: int64, d: int64, e: int32, f: int32, g: int32, h: int32) -> integer {
    if a - b * c > 0 {
        return 1
    }
    if b - c * d >= 0 {
        return 2
    }
    if e - f * g < 0 {
        return 5
    }
    if f - g * h >= 0 {
        return 6
    }
    return 0
}

export function cmp_to_zero_ex5(e: int32, f: int32, u: uint32) -> integer {
    if e + (f << 1) > 0 {
        return 1
    }
    if f - ((u >> 2) as int32) >= 0 {
        return 2
    }
    return 0
}

export function uint_lt_zero(a: uint8, b: uint16, c: uint32, d: uint64) -> integer {
    if a < 0 or b < 0 or c < 0 or d < 0 {
        return 1
    }
    return 0
}

export function uint_geq_zero(a: uint8, b: uint16, c: uint32, d: uint64) -> integer {
    if a >= 0 or b >= 0 or c >= 0 or d >= 0 {
        return 1
    }
    return 0
}

export function uint_gt_zero(a: uint8, b: uint16, c: uint32, d: uint64) -> integer {
    if a > 0 or b > 0 or c > 0 or d > 0 {
        return 1
    }
    return 0
}

export function uint_leq_zero(a: uint8, b: uint16, c: uint32, d: uint64) -> integer {
    if a <= 0 or b <= 0 or c <= 0 or d <= 0 {
        return 1
    }
    return 0
}

export function uint_lt_one(a: uint8, b: uint16, c: uint32, d: uint64) -> integer {
    if a < 1 or b < 1 or c < 1 or d < 1 {
        return 1
    }
    return 0
}

export function uint_geq_one(a: uint8, b: uint16, c: uint32, d: uint64) -> integer {
    if a >= 1 or b >= 1 or c >= 1 or d >= 1 {
        return 1
    }
    return 0
}

export function cmp_to_zero_u_ex1(a: uint8, b: uint16, c: uint32, d: uint64) -> integer {
    if 0 < a {
        return 1
    }
    if 0 < b {
        return 1
    }
    if 0 < c {
        return 1
    }
    if 0 < d {
        return 1
    }
    return 0
}

export function cmp_to_zero_u_ex2(a: uint8, b: uint16, c: uint32, d: uint64) -> integer {
    if a <= 0 {
        return 1
    }
    if b <= 0 {
        return 1
    }
    if c <= 0 {
        return 1
    }
    if d <= 0 {
        return 1
    }
    return 0
}

export function cmp_to_one_u_ex1(a: uint8, b: uint16, c: uint32, d: uint64) -> integer {
    if a < 1 {
        return 1
    }
    if b < 1 {
        return 1
    }
    if c < 1 {
        return 1
    }
    if d < 1 {
        return 1
    }
    return 0
}

export function cmp_to_one_u_ex2(a: uint8, b: uint16, c: uint32, d: uint64) -> integer {
    if 1 <= a {
        return 1
    }
    if 1 <= b {
        return 1
    }
    if 1 <= c {
        return 1
    }
    if 1 <= d {
        return 1
    }
    return 0
}

function equal_const_string1() -> boolean {
    let a = "A" as string
    let b = "Z" as string
    return a == b
}

function equal_var_string1(a: string) -> boolean {
    let b = "Z" as string
    return a[..<1] == b
}

function equal_const_string2() -> boolean {
    let a = "AA" as string
    let b = "ZZ" as string
    return a == b
}

function equal_var_string2(a: string) -> boolean {
    let b = "ZZ" as string
    return a[..<2] == b
}

function equal_const_string4() -> boolean {
    let a = "AAAA" as string
    let b = "ZZZZ" as string
    return a == b
}

function equal_var_string4(a: string) -> boolean {
    let b = "ZZZZ" as string
    return a[..<4] == b
}

function equal_const_string8() -> boolean {
    let a = "AAAAAAAA" as string
    let b = "ZZZZZZZZ" as string
    return a == b
}

function equal_var_string8(a: string) -> boolean {
    let b = "ZZZZZZZZ" as string
    return a[..<8] == b
}

function equal_var_string_no_spill(a: string, b: string) -> boolean {
    let s = "123456789012345678901234567890123" as string
    let memeq1 = a[..<33] == s
    let memeq2 = s == a[..<33]
    let memeq3 = s == b[..<33]
    return memeq1 and memeq2 and memeq3
}

function equal_var_string17(a: string) -> boolean {
    let b = "12345678901234567" as string
    return a[..<17] == b
}

function cmp_to_cmn(a: integer, b: integer, c: integer, d: integer) -> integer {
    let mutable c1: integer = 0
    let mutable c2: integer = 0
    let mutable c3: integer = 0
    let mutable c4: integer = 0
    let mutable c5: integer = 0
    let mutable c6: integer = 0
    let mutable c7: integer = 0
    let mutable c8: integer = 0
    let mutable c9: integer = 0
    let mutable c10: integer = 0
    let mutable c11: integer = 0
    if a < -8 {
        c1 = 1
    }
    if a + 1 == 0 {
        c2 = 1
    }
    if a + 3 != 0 {
        c3 = 1
    }
    if a + b == 0 {
        c4 = 1
    }
    if b + c != 0 {
        c5 = 1
    }
    if a == -c {
        c6 = 1
    }
    if b != -d {
        c7 = 1
    }
    if a * b + c == 0 {
        c8 = 1
    }
    if a * c + b != 0 {
        c9 = 1
    }
    if b * c - a == 0 {
        c10 = 1
    }
    if a * d - b != 0 {
        c11 = 1
    }
    return c1 + c2 + c3 + c4 + c5 + c6 + c7 + c8 + c9 + c10 + c11
}

function cmp_to_cmn_less_than(a: integer, b: integer, c: integer, d: integer) -> integer {
    let mutable c1: integer = 0
    let mutable c2: integer = 0
    let mutable c3: integer = 0
    let mutable c4: integer = 0
    if a + 1 < 0 {
        c1 = 1
    }
    if a + b < 0 {
        c2 = 1
    }
    if a * b + c < 0 {
        c3 = 1
    }
    if a - b * c < 0 {
        c4 = 1
    }
    return c1 + c2 + c3 + c4
}

function less128_signed32(x: int32) -> boolean {
    return x < 128
}

function less128_signed64(x: int64) -> boolean {
    return x < 128
}

function less128_unsigned32(x: uint32) -> boolean {
    return x < 128
}

function less128_unsigned64(x: uint64) -> boolean {
    return x < 128
}

function ge128_unsigned32(x: uint32) -> boolean {
    return x >= 128
}

function ge128_unsigned64(x: uint64) -> boolean {
    return x >= 128
}

function ge128_signed32(x: int32) -> boolean {
    return x >= 128
}

function ge128_signed64(x: int64) -> boolean {
    return x >= 128
}

function cmp_to_cmn_greater_than_equal(a: integer, b: integer, c: integer, d: integer) -> integer {
    let mutable c1: integer = 0
    let mutable c2: integer = 0
    let mutable c3: integer = 0
    let mutable c4: integer = 0
    if a + 1 >= 0 {
        c1 = 1
    }
    if a + b >= 0 {
        c2 = 1
    }
    if a * b + c >= 0 {
        c3 = 1
    }
    if a - b * c >= 0 {
        c4 = 1
    }
    return c1 + c2 + c3 + c4
}

function cmp1(val: string) -> boolean {
    let z: string = ""
    return z == val
}

function cmp2(val: string) -> boolean {
    let z: string = ""
    return val == z
}

function cmp3(val: string) -> boolean {
    let z = "food"
    return z == val
}

function cmp4(val: string) -> boolean {
    let z = "food"
    return val == z
}

function cmp5<T: Comparable>(val: T) -> boolean {
    let z: T = T::zero()
    return z == val
}

function cmp6<T: Comparable>(val: T) -> boolean {
    let z: T = T::zero()
    return val == z
}

function cmp7() {
    cmp5<string>("")
    cmp6<string>("")
}

export struct Point {
    export x: integer,
    export y: integer,
}

// invert_less_than_noov checks (LessThanNoov (InvertFlags x)) is lowered as
// CMP, CSET, CSEL instruction sequence. InvertFlags are only generated under
// certain conditions, see canonLessThan, so if the code below does not
// generate an InvertFlags OP, this check may fail.
function invert_less_than_noov(p1: Point, p2: Point, p3: Point) -> boolean {
    return (p1.x - p3.x) * (p2.y - p3.y) - (p2.x - p3.x) * (p1.y - p3.y) < 0
}

function cmpstring1(x: string, y: string) -> integer {
    if x < y {
        return -1
    }
    if x > y {
        return +1
    }
    return 0
}

function cmpstring2(x: string, y: string) -> integer {
    return cmp::compare(x, y)
}

function bijective_add(x: uint) -> boolean {
    return x + 1337 == 42
}

function bijective_sub1(x: uint) -> boolean {
    return x - 1337 == 42
}

function bijective_sub2(x: uint) -> boolean {
    return 1337 - x == 42
}

function bijective_xor(x: uint) -> boolean {
    return x ^ 1337 == 42
}

function bijective_com(x: uint) -> boolean {
    return ~x == 42
}

function bijective_neg(x: integer) -> boolean {
    return -x == 42
}

function bijective_mul(x: uint) -> boolean {
    return x * 1337 == 42
}
