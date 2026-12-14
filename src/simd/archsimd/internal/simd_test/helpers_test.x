// Copyright 2025 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
//go:build goexperiment.simd

// Translated from go1.27.5 src/simd/archsimd/internal/simd_test/helpers_test.go
module simd_test

import fmt
import math
import reflect
import simd.archsimd.internal.test_helpers
import testing
import unsafe

interface Signed = integer | int8 | int16 | int32 | int64

interface Unsigned = uint | uint8 | uint16 | uint32 | uint64 | uintptr

interface IntegerValue = integer | int8 | int16 | int32 | int64 | uint | uint8 | uint16 | uint32 | uint64 | uintptr

interface FloatValue = float32 | float

interface Number = integer | int8 | int16 | int32 | int64 | uint | uint8 | uint16 | uint32 | uint64 | uintptr | float32 | float

function check_slices<T: Number>(mutable t: &testing::T, got: [T], want: [T]) -> boolean {
    t.common.helper()
    return test_helpers::check_slices_log_input<T>(t, got, want, 0.0, nil)
}

function check_slices_log_input<T: Number>(mutable t: &testing::T, got: [T], want: [T], flakiness: float, log_input: () -> unit) -> boolean {
    t.common.helper()
    return test_helpers::check_slices_log_input<T>(t, got, want, flakiness, log_input)
}

// slice_of returns a slice n T's, with each
// element of the slice initialized to its
// index + 1.
function slice_of<T: Number>(n: integer) -> [T] {
    let mutable s = ([T])::with_length(n)
    {
        let mutable i = 0
        while i < n {
            s[i] = (i + 1) as T
            i += 1
        }
    }
    return s
}

function to_vect<T: Signed>(b: [boolean]) -> [T] {
    let mutable s = ([T])::with_length(b.length())
    for i in 0..<b.length() {
        if b[i] {
            s[i] = -1
        }
    }
    return s
}

// s64 converts a slice of some integer type into a slice of int64
function s64<T: Number>(s: [T]) -> [int64] {
    let is: any = s
    {
        let (r, ok) = try_as<[int64]>(is)
        if ok {
            return r
        }
    }
    let mutable r = ([int64])::with_length(s.length())
    for i in 0..<s.length() {
        r[i] = s[i] as int64
    }
    return r
}

// do implements slice part testing.  It repeatedly calls
// body on smaller and smaller slices and an output slice
// for the result, then compares the result to its own
// calculation of what the result should be.
export function do<T: Number>(t: &testing::T, n: integer, body: ([T], [T]) -> unit) {
    let a = slice_of<T>(n)
    let mutable b = slice_of<T>(n)
    {
        let mutable i = n
        while i >= 0 {
            let c = ([T])::with_length_and_capacity(n, n)
            body(a[..<i], c)
            check_slices(t, c, b)
            if i > 0 {
                b[i - 1] = 0 as T
            }
            i -= 1
        }
    }
}

// map3 returns a function that returns the slice of the results of applying
// input parameter elem to the respective elements of its 3 slice inputs.
function map3<T, U>(elem: (T, T, T) -> U) -> ([T], [T], [T]) -> [U] {
    return function(x: [T], y: [T], z: [T]) -> [U] {
        let mutable s = ([U])::with_length(x.length())
        for i in 0..<s.length() {
            s[i] = elem(x[i], y[i], z[i])
        }
        return s
    }
}

// map2 returns a function that returns the slice of the results of applying
// input parameter elem to the respective elements of its 2 slice inputs.
function map2<T, U>(elem: (T, T) -> U) -> ([T], [T]) -> [U] {
    return function(x: [T], y: [T]) -> [U] {
        let mutable s = ([U])::with_length(x.length())
        for i in 0..<s.length() {
            s[i] = elem(x[i], y[i])
        }
        return s
    }
}

// map1 returns a function that returns the slice of the results of applying
// input parameter elem to the respective elements of its single slice input.
function map1<T, U>(elem: (T) -> U) -> ([T]) -> [U] {
    return function(x: [T]) -> [U] {
        let mutable s = ([U])::with_length(x.length())
        for i in 0..<s.length() {
            s[i] = elem(x[i])
        }
        return s
    }
}

// map1n returns a function that returns the slice of the results of applying
// input parameter elem to the respective elements of its single slice input,
// extended (with zero values) or truncated to length n.
function map1n<T, U>(elem: (T) -> U, n: integer) -> ([T]) -> [U] {
    return function(x: [T]) -> [U] {
        let mutable s = ([U])::with_length(n)
        for i in 0..<min(x.length(), n) {
            s[i] = elem(x[i])
        }
        return s
    }
}

// map_compare returns a function that returns the slice of the results of applying
// comparison function elem to the respective elements of its two slice inputs,
// and returns -1 if the comparison is true, 0 otherwise.
function map_compare<T: Number>(elem: (T, T) -> boolean) -> ([T], [T]) -> [int64] {
    return function(x: [T], y: [T]) -> [int64] {
        let mutable s = ([int64])::with_length(x.length())
        for i in 0..<s.length() {
            if elem(x[i], y[i]) {
                s[i] = -1
            }
        }
        return s
    }
}

// n_of returns a slice of length n whose elements are taken
// from input slice s.
function n_of<T>(n: integer, s: [T]) -> [T] {
    if s.length() >= n {
        return s
    }
    let mutable r = ([T])::with_length(n)
    for i in 0..<r.length() {
        r[i] = s[i % s.length()]
    }
    return r
}

// grouped2 takes a function that applies to a 128-bit group and returns a
// function that applies to arbitrary length vectors.
function grouped2<T>(fg: ([T], [T]) -> [T]) -> ([T], [T]) -> [T] {
    return function(x: [T], y: [T]) -> [T] {
        let z = ([T])::with_length(x.length())
        let group_elems = 128 / ((8 * unsafe::sizeof(*(&T::zero()))) as integer)
        {
            let mutable i = 0
            while i < z.length() {
                let zg = fg(x[i..][..<group_elems], y[i..][..<group_elems])
                if zg.length() != group_elems {
                    panic(fmt::sprintf("got %d elements, want %d", zg.length(), group_elems))
                }
                z[i..].copy_from(zg)
                i += group_elems
            }
        }
        return z
    }
}

export const PN22 = 1.0 / 1024 / 1024 / 4

export const PN24 = 1.0 / 1024 / 1024 / 16

export const PN53 = PN24 * PN24 / 32

export const F0 = (1.0 + 513 * PN22 / 2) as float32

export const F1 = (1.0 + 511 * PN22 * 8) as float32

export const AEASY = (2046 * PN53) as float32

export const AHARD = (2047 * PN53) as float32

let zero = 0.0

let nzero = -zero

let inf = 1 / zero

let ninf = -1 / zero

let nan = math::nan()

let snan32 = math::float32frombits(0x7f800001)

let snan64 = math::float64frombits(0x7ff0000000000001)

// N controls how large the test vectors are
export const N = 144

let float32s = n_of(N, [
    inf as float32, ninf as float32, 1, nan as float32, snan32, -(nan as float32), -snan32,
    zero as float32, 2, nan as float32, zero as float32, 3, (-zero) as float32,
    (1.0 / zero) as float32, (-1.0 / zero) as float32, 1.0 / 2, 1.0 / 4, 1.0 / 8, 1.0 / 1000,
    1.0 / 1000000, 1, -1, 0, 2, -2, 3, -3, math::MAX_FLOAT32, 1 / math::MAX_FLOAT32, 10, -10,
    100, 20, -20, 300, -300, -4000, -80, -160, -3200, -64, -4, -8, -16, -32, -64
])

let float64s = n_of(N, [
    inf, ninf, nan, snan64, -nan, -snan64, zero, -zero, 1 / zero, -1 / zero, 0.0001, 0.0000001,
    1, -1, 0, 2, -2, 3, -3, math::MAX_FLOAT64, 1.0 / math::MAX_FLOAT64, 10, -10, 100, 20, -20,
    300, -300, -4000, -80, -16, -32, -64
])

let int32s = n_of(N, [
    1, -1, 0, 2, 4, 8, 1024, 0xffffff, -0xffffff, 0x55555, 0x77777, 0xccccc, -0x55555,
    -0x77777, -0xccccc, -4, -8, -16, -32, -64
])

let uint32s = n_of(N, [
    1, 0, 2, 4, 8, 1024, 0xffffff, ~(0xffffff as uint32), 0x55555, 0x77777, 0xccccc,
    ~(0x55555 as uint32), ~(0x77777 as uint32), ~(0xccccc as uint32)
])

let int64s = n_of(N, [
    1, -1, 0, 2, 4, 8, 1024, 0xffffff, -0xffffff, 0x55555, 0x77777, 0xccccc, -0x55555,
    -0x77777, -0xccccc, -4, -8, -16, -32, -64
])

let uint64s = n_of(N, [
    1, 0, 2, 4, 8, 1024, 0xffffff, ~(0xffffff as uint64), 0x55555, 0x77777, 0xccccc,
    ~(0x55555 as uint64), ~(0x77777 as uint64), ~(0xccccc as uint64)
])

let int16s = n_of(N, [
    1, -1, 0, 2, 4, 8, 1024, 3, 5, 7, 11, 13, 3000, 5555, 7777, 11111, 32767, 32766, -32767,
    -32768, -11111, -4, -8, -16, -32, -64
])

let uint16s = n_of(N, [
    1, 0, 2, 4, 8, 1024, 3, 5, 7, 11, 13, 3000, 5555, 7777, 11111, 32767, 32766, 32768, 65535,
    45678, 56789
])

let int8s = n_of(N, [
    0, 1, 2, 3, 5, 7, 11, 22, 33, 55, 77, 121, 127, -1, -2, -3, -5, -7, -11, -77, -121, -127,
    -128, 4, 8, 16, 32, 64, -4, -8, -16, -32, -64
])

let uint8s = n_of(N, [0, 1, 2, 3, 5, 7, 11, 22, 33, 55, 77, 121, 127, 128, 255, 233, 211, 177, 144, 4, 8, 16, 32, 64])

let bools = n_of(N, [
    true, false, true, true, false, false, true, true, true, false, false, false, true, true,
    true, true, false, false, false, false
])

function for_slice<T: Number>(mutable t: &testing::T, s: [T], n: integer, f: ([T]) -> boolean) {
    t.common.helper()
    {
        let mutable i = 0
        while i < s.length() - n {
            if not f(s[i..<i + n]) {
                return
            }
            i += 1
        }
    }
}

function for_slice_pair<T: Number>(mutable t: &testing::T, s: [T], n: integer, f: ([T], [T]) -> boolean) {
    t.common.helper()
    {
        let mutable i = 0
        while i < s.length() - n {
            {
                let mutable j = 0
                while j < s.length() - n {
                    if not f(s[i..<i + n], s[j..<j + n]) {
                        return
                    }
                    j += 1
                }
            }
            i += 1
        }
    }
}

function for_slice_triple<T: Number>(mutable t: &testing::T, s: [T], n: integer, f: ([T], [T], [T]) -> boolean) {
    t.common.helper()
    {
        let mutable i = 0
        while i < s.length() - n {
            {
                let mutable j = 0
                while j < s.length() - n {
                    {
                        let mutable k = 0
                        while k < s.length() - n {
                            if not f(s[i..<i + n], s[j..<j + n], s[k..<k + n]) {
                                return
                            }
                            k += 3
                        }
                    }
                    j += 3
                }
            }
            i += 3
        }
    }
}

function for_slice_mixed<D: Number, S: Number>(mutable t: &testing::T, d: [D], s: [S], n: integer, f: ([D], [S]) -> boolean) {
    t.common.helper()
    {
        let mutable i = 0
        while i < d.length() - n {
            {
                let mutable j = 0
                while j < s.length() - n {
                    if not f(d[i..<i + n], s[j..<j + n]) {
                        return
                    }
                    j += 1
                }
            }
            i += 1
        }
    }
}

function for_slice_pair_masked<T: Number>(mutable t: &testing::T, s: [T], n: integer, f: ([T], [T], [boolean]) -> boolean) {
    t.common.helper()
    let m = bools
    {
        let mutable i = 0
        while i < s.length() - n {
            {
                let mutable j = 0
                while j < s.length() - n {
                    {
                        let mutable k = 0
                        while k < m.length() - n {
                            if not f(s[i..<i + n], s[j..<j + n], m[k..<k + n]) {
                                return
                            }
                            k += 3
                        }
                    }
                    j += 3
                }
            }
            i += 3
        }
    }
}

//go:noinline
function hide_const<T: Number>(x: T) -> T {
    return x
}

function test_store_part_rv<T: Number, V>(mutable t: &testing::T, name: string, n: integer, val: V, store_part: (V, [T]) -> integer) {
    t.common.helper()
    {
        let s = ([T])::with_length(0)
        let rv = store_part(val, s)
        if rv != 0 {
            t.common.errorf("%s: StorePart on empty slice returned %d, expected 0", name, rv)
        }
    }
    {
        let s = ([T])::with_length(1)
        let rv = store_part(val, s)
        if rv != 1 {
            t.common.errorf("%s: StorePart on 1-element slice returned %d, expected 1", name, rv)
        }
    }
    {
        let s = ([T])::with_length(n + 5)
        let rv = store_part(val, s)
        if rv != n {
            t.common.errorf("%s: StorePart on %d-element slice (longer than %d) returned %d, expected %d", name, n + 5, n, rv, n)
        }
    }
}

export interface HasLenAndStorePart<T: Number> {
    function store_part(s: [T]) -> integer
    function len() -> integer
}

function test_store_part_return_value<T: Number, V: HasLenAndStorePart<T>>(mutable t: &testing::T) {
    t.common.helper()
    let v: V = V::zero()
    let n = v.len()
    let name = reflect::type_of(v).name()
    {
        let s = ([T])::with_length(0)
        let rv = v.store_part(s)
        if rv != 0 {
            t.common.errorf("%s: StorePart on empty slice returned %d, expected 0", name, rv)
        }
    }
    {
        let s = ([T])::with_length(1)
        let rv = v.store_part(s)
        if rv != 1 {
            t.common.errorf("%s: StorePart on 1-element slice returned %d, expected 1", name, rv)
        }
    }
    {
        let s = ([T])::with_length(n + 5)
        let rv = v.store_part(s)
        if rv != n {
            t.common.errorf("%s: StorePart on %d-element slice (longer than %d) returned %d, expected %d", name, n + 5, n, rv, n)
        }
    }
    t.common.logf("tested %s", name)
}
