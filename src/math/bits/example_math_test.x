// Copyright 2021 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/math/bits/example_math_test.go
module bits_test

import fmt
import math.bits
import unsafe as _

//go:linkname example_add32 math/bits.ExampleAdd32
export function example_add32() {
    let mutable n1: [uint32] = [33, 12]
    let mutable n2: [uint32] = [21, 23]
    let (mutable d1, mutable carry) = bits::add32(n1[1], n2[1], 0)
    let (mutable d0, _) = bits::add32(n1[0], n2[0], carry)
    let mutable nsum: [uint32] = [d0, d1]
    fmt::printf("%v + %v = %v (carry bit was %v)\n", n1, n2, nsum, carry)
    n1 = [1, 0x80000000]
    n2 = [1, 0x80000000]
    (d1, carry) = bits::add32(n1[1], n2[1], 0)
    (d0, _) = bits::add32(n1[0], n2[0], carry)
    nsum = [d0, d1]
    fmt::printf("%v + %v = %v (carry bit was %v)\n", n1, n2, nsum, carry)
}

//go:linkname example_add64 math/bits.ExampleAdd64
export function example_add64() {
    let mutable n1: [uint64] = [33, 12]
    let mutable n2: [uint64] = [21, 23]
    let (mutable d1, mutable carry) = bits::add64(n1[1], n2[1], 0)
    let (mutable d0, _) = bits::add64(n1[0], n2[0], carry)
    let mutable nsum: [uint64] = [d0, d1]
    fmt::printf("%v + %v = %v (carry bit was %v)\n", n1, n2, nsum, carry)
    n1 = [1, 0x8000000000000000]
    n2 = [1, 0x8000000000000000]
    (d1, carry) = bits::add64(n1[1], n2[1], 0)
    (d0, _) = bits::add64(n1[0], n2[0], carry)
    nsum = [d0, d1]
    fmt::printf("%v + %v = %v (carry bit was %v)\n", n1, n2, nsum, carry)
}

//go:linkname example_sub32 math/bits.ExampleSub32
export function example_sub32() {
    let mutable n1: [uint32] = [33, 23]
    let mutable n2: [uint32] = [21, 12]
    let (mutable d1, mutable carry) = bits::sub32(n1[1], n2[1], 0)
    let (mutable d0, _) = bits::sub32(n1[0], n2[0], carry)
    let mutable nsum: [uint32] = [d0, d1]
    fmt::printf("%v - %v = %v (carry bit was %v)\n", n1, n2, nsum, carry)
    n1 = [3, 0x7fffffff]
    n2 = [1, 0x80000000]
    (d1, carry) = bits::sub32(n1[1], n2[1], 0)
    (d0, _) = bits::sub32(n1[0], n2[0], carry)
    nsum = [d0, d1]
    fmt::printf("%v - %v = %v (carry bit was %v)\n", n1, n2, nsum, carry)
}

//go:linkname example_sub64 math/bits.ExampleSub64
export function example_sub64() {
    let mutable n1: [uint64] = [33, 23]
    let mutable n2: [uint64] = [21, 12]
    let (mutable d1, mutable carry) = bits::sub64(n1[1], n2[1], 0)
    let (mutable d0, _) = bits::sub64(n1[0], n2[0], carry)
    let mutable nsum: [uint64] = [d0, d1]
    fmt::printf("%v - %v = %v (carry bit was %v)\n", n1, n2, nsum, carry)
    n1 = [3, 0x7fffffffffffffff]
    n2 = [1, 0x8000000000000000]
    (d1, carry) = bits::sub64(n1[1], n2[1], 0)
    (d0, _) = bits::sub64(n1[0], n2[0], carry)
    nsum = [d0, d1]
    fmt::printf("%v - %v = %v (carry bit was %v)\n", n1, n2, nsum, carry)
}

//go:linkname example_mul32 math/bits.ExampleMul32
export function example_mul32() {
    let mutable n1: [uint32] = [0, 12]
    let mutable n2: [uint32] = [0, 12]
    let (mutable hi, mutable lo) = bits::mul32(n1[1], n2[1])
    let mutable nsum: [uint32] = [hi, lo]
    fmt::printf("%v * %v = %v\n", n1[1], n2[1], nsum)
    n1 = [0, 0x80000000]
    n2 = [0, 2]
    (hi, lo) = bits::mul32(n1[1], n2[1])
    nsum = [hi, lo]
    fmt::printf("%v * %v = %v\n", n1[1], n2[1], nsum)
}

//go:linkname example_mul64 math/bits.ExampleMul64
export function example_mul64() {
    let mutable n1: [uint64] = [0, 12]
    let mutable n2: [uint64] = [0, 12]
    let (mutable hi, mutable lo) = bits::mul64(n1[1], n2[1])
    let mutable nsum: [uint64] = [hi, lo]
    fmt::printf("%v * %v = %v\n", n1[1], n2[1], nsum)
    n1 = [0, 0x8000000000000000]
    n2 = [0, 2]
    (hi, lo) = bits::mul64(n1[1], n2[1])
    nsum = [hi, lo]
    fmt::printf("%v * %v = %v\n", n1[1], n2[1], nsum)
}

//go:linkname example_div32 math/bits.ExampleDiv32
export function example_div32() {
    let mutable n1: [uint32] = [0, 6]
    let mutable n2: [uint32] = [0, 3]
    let (mutable quo, mutable rem) = bits::div32(n1[0], n1[1], n2[1])
    let mutable nsum: [uint32] = [quo, rem]
    fmt::printf("[%v %v] / %v = %v\n", n1[0], n1[1], n2[1], nsum)
    n1 = [2, 0x80000000]
    n2 = [0, 0x80000000]
    (quo, rem) = bits::div32(n1[0], n1[1], n2[1])
    nsum = [quo, rem]
    fmt::printf("[%v %v] / %v = %v\n", n1[0], n1[1], n2[1], nsum)
}

//go:linkname example_div64 math/bits.ExampleDiv64
export function example_div64() {
    let mutable n1: [uint64] = [0, 6]
    let mutable n2: [uint64] = [0, 3]
    let (mutable quo, mutable rem) = bits::div64(n1[0], n1[1], n2[1])
    let mutable nsum: [uint64] = [quo, rem]
    fmt::printf("[%v %v] / %v = %v\n", n1[0], n1[1], n2[1], nsum)
    n1 = [2, 0x8000000000000000]
    n2 = [0, 0x8000000000000000]
    (quo, rem) = bits::div64(n1[0], n1[1], n2[1])
    nsum = [quo, rem]
    fmt::printf("[%v %v] / %v = %v\n", n1[0], n1[1], n2[1], nsum)
}
