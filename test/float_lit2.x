// run
// Check conversion of constant to float32/float64 near min/max boundaries.
// Copyright 2014 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.1 — test/float_lit2.x
module main

import fmt
import math

const TWO24 = 1.0 * (1 << 24)

const TWO53 = 1.0 * (1 << 53)

const TWO64 = 1.0 * (1 << 64)

const TWO128 = TWO64 * TWO64

const TWO256 = TWO128 * TWO128

const TWO512 = TWO256 * TWO256

const TWO768 = TWO512 * TWO256

const TWO1024 = TWO512 * TWO512

const ULP32 = TWO128 / TWO24

const MAX32 = TWO128 - ULP32

const ULP64 = TWO1024 / TWO53

const MAX64 = TWO1024 - ULP64

let cvt: [struct { bits: uint64, exact: any, approx: any, text: string }] = [struct { bits: uint64, exact: any, approx: any, text: string } {
    bits: 0x7f7ffffe,
    exact: (MAX32 - ULP32) as float32,
    approx: (MAX32 - ULP32 - ULP32 / 2) as float32,
    text: "max32 - ulp32 - ulp32/2",
}, struct { bits: uint64, exact: any, approx: any, text: string } {
    bits: 0x7f7ffffe,
    exact: (MAX32 - ULP32) as float32,
    approx: (MAX32 - ULP32) as float32,
    text: "max32 - ulp32",
}, struct { bits: uint64, exact: any, approx: any, text: string } {
    bits: 0x7f7ffffe,
    exact: (MAX32 - ULP32) as float32,
    approx: (MAX32 - ULP32 / 2) as float32,
    text: "max32 - ulp32/2",
}, struct { bits: uint64, exact: any, approx: any, text: string } {
    bits: 0x7f7ffffe,
    exact: (MAX32 - ULP32) as float32,
    approx: (MAX32 - ULP32 + ULP32 / 2) as float32,
    text: "max32 - ulp32 + ulp32/2",
}, struct { bits: uint64, exact: any, approx: any, text: string } {
    bits: 0x7f7fffff,
    exact: MAX32 as float32,
    approx: (MAX32 - ULP32 + ULP32 / 2 + ULP32 / TWO64) as float32,
    text: "max32 - ulp32 + ulp32/2 + ulp32/two64",
}, struct { bits: uint64, exact: any, approx: any, text: string } {
    bits: 0x7f7fffff,
    exact: MAX32 as float32,
    approx: (MAX32 - ULP32 / 2 + ULP32 / TWO64) as float32,
    text: "max32 - ulp32/2 + ulp32/two64",
}, struct { bits: uint64, exact: any, approx: any, text: string } {
    bits: 0x7f7fffff,
    exact: MAX32 as float32,
    approx: MAX32 as float32,
    text: "max32",
}, struct { bits: uint64, exact: any, approx: any, text: string } {
    bits: 0x7f7fffff,
    exact: MAX32 as float32,
    approx: (MAX32 + ULP32 / 2 - ULP32 / TWO64) as float32,
    text: "max32 + ulp32/2 - ulp32/two64",
}, struct { bits: uint64, exact: any, approx: any, text: string } {
    bits: 0xff7ffffe,
    exact: (-(MAX32 - ULP32)) as float32,
    approx: (-(MAX32 - ULP32 - ULP32 / 2)) as float32,
    text: "-(max32 - ulp32 - ulp32/2)",
}, struct { bits: uint64, exact: any, approx: any, text: string } {
    bits: 0xff7ffffe,
    exact: (-(MAX32 - ULP32)) as float32,
    approx: (-(MAX32 - ULP32)) as float32,
    text: "-(max32 - ulp32)",
}, struct { bits: uint64, exact: any, approx: any, text: string } {
    bits: 0xff7ffffe,
    exact: (-(MAX32 - ULP32)) as float32,
    approx: (-(MAX32 - ULP32 / 2)) as float32,
    text: "-(max32 - ulp32/2)",
}, struct { bits: uint64, exact: any, approx: any, text: string } {
    bits: 0xff7ffffe,
    exact: (-(MAX32 - ULP32)) as float32,
    approx: (-(MAX32 - ULP32 + ULP32 / 2)) as float32,
    text: "-(max32 - ulp32 + ulp32/2)",
}, struct { bits: uint64, exact: any, approx: any, text: string } {
    bits: 0xff7fffff,
    exact: (-MAX32) as float32,
    approx: (-(MAX32 - ULP32 + ULP32 / 2 + ULP32 / TWO64)) as float32,
    text: "-(max32 - ulp32 + ulp32/2 + ulp32/two64)",
}, struct { bits: uint64, exact: any, approx: any, text: string } {
    bits: 0xff7fffff,
    exact: (-MAX32) as float32,
    approx: (-(MAX32 - ULP32 / 2 + ULP32 / TWO64)) as float32,
    text: "-(max32 - ulp32/2 + ulp32/two64)",
}, struct { bits: uint64, exact: any, approx: any, text: string } {
    bits: 0xff7fffff,
    exact: (-MAX32) as float32,
    approx: (-MAX32) as float32,
    text: "-(max32)",
}, struct { bits: uint64, exact: any, approx: any, text: string } {
    bits: 0xff7fffff,
    exact: (-MAX32) as float32,
    approx: (-(MAX32 + ULP32 / 2 - ULP32 / TWO64)) as float32,
    text: "-(max32 + ulp32/2 - ulp32/two64)",
}, struct { bits: uint64, exact: any, approx: any, text: string } {
    bits: 0x7f7fffff,
    exact: MAX32 as float32,
    approx: (MAX32 - ULP32 + ULP32 / 2 + 1) as float32,
    text: "max32 - ulp32 + ulp32/2 + 1",
}, struct { bits: uint64, exact: any, approx: any, text: string } {
    bits: 0x7f7fffff,
    exact: MAX32 as float32,
    approx: (MAX32 - ULP32 / 2 + 1) as float32,
    text: "max32 - ulp32/2 + 1",
}, struct { bits: uint64, exact: any, approx: any, text: string } {
    bits: 0x7f7fffff,
    exact: MAX32 as float32,
    approx: (MAX32 + ULP32 / 2 - 1) as float32,
    text: "max32 + ulp32/2 - 1",
}, struct { bits: uint64, exact: any, approx: any, text: string } {
    bits: 0xff7fffff,
    exact: (-MAX32) as float32,
    approx: (-(MAX32 - ULP32 + ULP32 / 2 + 1)) as float32,
    text: "-(max32 - ulp32 + ulp32/2 + 1)",
}, struct { bits: uint64, exact: any, approx: any, text: string } {
    bits: 0xff7fffff,
    exact: (-MAX32) as float32,
    approx: (-(MAX32 - ULP32 / 2 + 1)) as float32,
    text: "-(max32 - ulp32/2 + 1)",
}, struct { bits: uint64, exact: any, approx: any, text: string } {
    bits: 0xff7fffff,
    exact: (-MAX32) as float32,
    approx: (-(MAX32 + ULP32 / 2 - 1)) as float32,
    text: "-(max32 + ulp32/2 - 1)",
}, struct { bits: uint64, exact: any, approx: any, text: string } {
    bits: 0x7f7fffff,
    exact: MAX32 as float32,
    approx: (MAX32 - ULP32 + ULP32 / 2 + 1 / TWO128) as float32,
    text: "max32 - ulp32 + ulp32/2 + 1/two128",
}, struct { bits: uint64, exact: any, approx: any, text: string } {
    bits: 0x7f7fffff,
    exact: MAX32 as float32,
    approx: (MAX32 - ULP32 / 2 + 1 / TWO128) as float32,
    text: "max32 - ulp32/2 + 1/two128",
}, struct { bits: uint64, exact: any, approx: any, text: string } {
    bits: 0x7f7fffff,
    exact: MAX32 as float32,
    approx: (MAX32 + ULP32 / 2 - 1 / TWO128) as float32,
    text: "max32 + ulp32/2 - 1/two128",
}, struct { bits: uint64, exact: any, approx: any, text: string } {
    bits: 0xff7fffff,
    exact: (-MAX32) as float32,
    approx: (-(MAX32 - ULP32 + ULP32 / 2 + 1 / TWO128)) as float32,
    text: "-(max32 - ulp32 + ulp32/2 + 1/two128)",
}, struct { bits: uint64, exact: any, approx: any, text: string } {
    bits: 0xff7fffff,
    exact: (-MAX32) as float32,
    approx: (-(MAX32 - ULP32 / 2 + 1 / TWO128)) as float32,
    text: "-(max32 - ulp32/2 + 1/two128)",
}, struct { bits: uint64, exact: any, approx: any, text: string } {
    bits: 0xff7fffff,
    exact: (-MAX32) as float32,
    approx: (-(MAX32 + ULP32 / 2 - 1 / TWO128)) as float32,
    text: "-(max32 + ulp32/2 - 1/two128)",
}, struct { bits: uint64, exact: any, approx: any, text: string } {
    bits: 0x7feffffffffffffe,
    exact: (MAX64 - ULP64) as float,
    approx: (MAX64 - ULP64 - ULP64 / 2) as float,
    text: "max64 - ulp64 - ulp64/2",
}, struct { bits: uint64, exact: any, approx: any, text: string } {
    bits: 0x7feffffffffffffe,
    exact: (MAX64 - ULP64) as float,
    approx: (MAX64 - ULP64) as float,
    text: "max64 - ulp64",
}, struct { bits: uint64, exact: any, approx: any, text: string } {
    bits: 0x7feffffffffffffe,
    exact: (MAX64 - ULP64) as float,
    approx: (MAX64 - ULP64 / 2) as float,
    text: "max64 - ulp64/2",
}, struct { bits: uint64, exact: any, approx: any, text: string } {
    bits: 0x7feffffffffffffe,
    exact: (MAX64 - ULP64) as float,
    approx: (MAX64 - ULP64 + ULP64 / 2) as float,
    text: "max64 - ulp64 + ulp64/2",
}, struct { bits: uint64, exact: any, approx: any, text: string } {
    bits: 0x7fefffffffffffff,
    exact: MAX64 as float,
    approx: (MAX64 - ULP64 + ULP64 / 2 + ULP64 / TWO64) as float,
    text: "max64 - ulp64 + ulp64/2 + ulp64/two64",
}, struct { bits: uint64, exact: any, approx: any, text: string } {
    bits: 0x7fefffffffffffff,
    exact: MAX64 as float,
    approx: (MAX64 - ULP64 / 2 + ULP64 / TWO64) as float,
    text: "max64 - ulp64/2 + ulp64/two64",
}, struct { bits: uint64, exact: any, approx: any, text: string } {
    bits: 0x7fefffffffffffff,
    exact: MAX64 as float,
    approx: MAX64 as float,
    text: "max64",
}, struct { bits: uint64, exact: any, approx: any, text: string } {
    bits: 0x7fefffffffffffff,
    exact: MAX64 as float,
    approx: (MAX64 + ULP64 / 2 - ULP64 / TWO64) as float,
    text: "max64 + ulp64/2 - ulp64/two64",
}, struct { bits: uint64, exact: any, approx: any, text: string } {
    bits: 0xffeffffffffffffe,
    exact: (-(MAX64 - ULP64)) as float,
    approx: (-(MAX64 - ULP64 - ULP64 / 2)) as float,
    text: "-(max64 - ulp64 - ulp64/2)",
}, struct { bits: uint64, exact: any, approx: any, text: string } {
    bits: 0xffeffffffffffffe,
    exact: (-(MAX64 - ULP64)) as float,
    approx: (-(MAX64 - ULP64)) as float,
    text: "-(max64 - ulp64)",
}, struct { bits: uint64, exact: any, approx: any, text: string } {
    bits: 0xffeffffffffffffe,
    exact: (-(MAX64 - ULP64)) as float,
    approx: (-(MAX64 - ULP64 / 2)) as float,
    text: "-(max64 - ulp64/2)",
}, struct { bits: uint64, exact: any, approx: any, text: string } {
    bits: 0xffeffffffffffffe,
    exact: (-(MAX64 - ULP64)) as float,
    approx: (-(MAX64 - ULP64 + ULP64 / 2)) as float,
    text: "-(max64 - ulp64 + ulp64/2)",
}, struct { bits: uint64, exact: any, approx: any, text: string } {
    bits: 0xffefffffffffffff,
    exact: (-MAX64) as float,
    approx: (-(MAX64 - ULP64 + ULP64 / 2 + ULP64 / TWO64)) as float,
    text: "-(max64 - ulp64 + ulp64/2 + ulp64/two64)",
}, struct { bits: uint64, exact: any, approx: any, text: string } {
    bits: 0xffefffffffffffff,
    exact: (-MAX64) as float,
    approx: (-(MAX64 - ULP64 / 2 + ULP64 / TWO64)) as float,
    text: "-(max64 - ulp64/2 + ulp64/two64)",
}, struct { bits: uint64, exact: any, approx: any, text: string } {
    bits: 0xffefffffffffffff,
    exact: (-MAX64) as float,
    approx: (-MAX64) as float,
    text: "-(max64)",
}, struct { bits: uint64, exact: any, approx: any, text: string } {
    bits: 0xffefffffffffffff,
    exact: (-MAX64) as float,
    approx: (-(MAX64 + ULP64 / 2 - ULP64 / TWO64)) as float,
    text: "-(max64 + ulp64/2 - ulp64/two64)",
}, struct { bits: uint64, exact: any, approx: any, text: string } {
    bits: 0x7fefffffffffffff,
    exact: MAX64 as float,
    approx: (MAX64 - ULP64 + ULP64 / 2 + TWO768) as float,
    text: "max64 - ulp64 + ulp64/2 + two768",
}, struct { bits: uint64, exact: any, approx: any, text: string } {
    bits: 0x7fefffffffffffff,
    exact: MAX64 as float,
    approx: (MAX64 - ULP64 / 2 + TWO768) as float,
    text: "max64 - ulp64/2 + two768",
}, struct { bits: uint64, exact: any, approx: any, text: string } {
    bits: 0x7fefffffffffffff,
    exact: MAX64 as float,
    approx: (MAX64 + ULP64 / 2 - TWO768) as float,
    text: "max64 + ulp64/2 - two768",
}, struct { bits: uint64, exact: any, approx: any, text: string } {
    bits: 0xffefffffffffffff,
    exact: (-MAX64) as float,
    approx: (-(MAX64 - ULP64 + ULP64 / 2 + TWO768)) as float,
    text: "-(max64 - ulp64 + ulp64/2 + two768)",
}, struct { bits: uint64, exact: any, approx: any, text: string } {
    bits: 0xffefffffffffffff,
    exact: (-MAX64) as float,
    approx: (-(MAX64 - ULP64 / 2 + TWO768)) as float,
    text: "-(max64 - ulp64/2 + two768)",
}, struct { bits: uint64, exact: any, approx: any, text: string } {
    bits: 0xffefffffffffffff,
    exact: (-MAX64) as float,
    approx: (-(MAX64 + ULP64 / 2 - TWO768)) as float,
    text: "-(max64 + ulp64/2 - two768)",
}]

let bugged = false

function bug() {
    if not bugged {
        bugged = true
        fmt::println("BUG")
    }
}

function main() {
    let u64 = math::float64frombits(0x7fefffffffffffff) - math::float64frombits(0x7feffffffffffffe)
    if ULP64 != u64 {
        bug()
        fmt::printf("ulp64=%g, want %g", ULP64, u64)
    }
    let u32 = math::float32frombits(0x7f7fffff) - math::float32frombits(0x7f7ffffe)
    if ULP32 != u32 {
        bug()
        fmt::printf("ulp32=%g, want %g", ULP32, u32)
    }
    for c in cvt {
        if bits(c.exact) != c.bits {
            bug()
            fmt::printf("%s: inconsistent table: bits=%#x (%g) but exact=%g (%#x)\n", c.text, c.bits, from_bits(c.bits, c.exact), c.exact, bits(c.exact))
        }
        if c.approx != c.exact or bits(c.approx) != c.bits {
            bug()
            fmt::printf("%s: have %g (%#x) want %g (%#x)\n", c.text, c.approx, bits(c.approx), c.exact, c.bits)
        }
    }
}

function bits(x: any) -> any {
    when x is {
        float32 as x => {
            return math::float32bits(x) as uint64
        }
        float as x => {
            return math::float64bits(x)
        }
    }
    return 0
}

function from_bits(b: uint64, x: any) -> any {
    when x is {
        float32 => {
            return math::float32frombits(b as uint32)
        }
        float => {
            return math::float64frombits(b)
        }
    }
    return "?"
}
