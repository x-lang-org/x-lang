// Copyright 2021 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/cmd/compile/internal/test/switch_test.go
module test

import math.bits
import testing

export function benchmark_switch8_predictable(b: &testing::B) {
    benchmark_switch8(b, true)
}

export function benchmark_switch8_unpredictable(b: &testing::B) {
    benchmark_switch8(b, false)
}

function benchmark_switch8(b: &testing::B, predictable: boolean) {
    let mutable n = 0
    let mutable rng = new_rng()
    {
        let mutable i = 0
        while i < b.n {
            rng = rng.next(predictable)
            when rng.value() & 7 is {
                0 => {
                    n += 1
                }
                1 => {
                    n += 2
                }
                2 => {
                    n += 3
                }
                3 => {
                    n += 4
                }
                4 => {
                    n += 5
                }
                5 => {
                    n += 6
                }
                6 => {
                    n += 7
                }
                7 => {
                    n += 8
                }
            }
            i += 1
        }
    }
    sink = n
}

export function benchmark_switch32_predictable(b: &testing::B) {
    benchmark_switch32(b, true)
}

export function benchmark_switch32_unpredictable(b: &testing::B) {
    benchmark_switch32(b, false)
}

function benchmark_switch32(b: &testing::B, predictable: boolean) {
    let mutable n = 0
    let mutable rng = new_rng()
    {
        let mutable i = 0
        while i < b.n {
            rng = rng.next(predictable)
            when rng.value() & 31 is {
                0 | 1 | 2 => {
                    n += 1
                }
                4 | 5 | 6 => {
                    n += 2
                }
                8 | 9 | 10 => {
                    n += 3
                }
                12 | 13 | 14 => {
                    n += 4
                }
                16 | 17 | 18 => {
                    n += 5
                }
                20 | 21 | 22 => {
                    n += 6
                }
                24 | 25 | 26 => {
                    n += 7
                }
                28 | 29 | 30 => {
                    n += 8
                }
                _ => {
                    n += 9
                }
            }
            i += 1
        }
    }
    sink = n
}

export function benchmark_switch_string_predictable(b: &testing::B) {
    benchmark_switch_string(b, true)
}

export function benchmark_switch_string_unpredictable(b: &testing::B) {
    benchmark_switch_string(b, false)
}

function benchmark_switch_string(b: &testing::B, predictable: boolean) {
    let a = ["foo", "foo1", "foo22", "foo333", "foo4444", "foo55555", "foo666666", "foo7777777"]
    let mutable n = 0
    let mutable rng = new_rng()
    {
        let mutable i = 0
        while i < b.n {
            rng = rng.next(predictable)
            when a[rng.value() & 7] is {
                "foo" => {
                    n += 1
                }
                "foo1" => {
                    n += 2
                }
                "foo22" => {
                    n += 3
                }
                "foo333" => {
                    n += 4
                }
                "foo4444" => {
                    n += 5
                }
                "foo55555" => {
                    n += 6
                }
                "foo666666" => {
                    n += 7
                }
                "foo7777777" => {
                    n += 8
                }
            }
            i += 1
        }
    }
    sink = n
}

export function benchmark_switch_type_predictable(b: &testing::B) {
    benchmark_switch_type(b, true)
}

export function benchmark_switch_type_unpredictable(b: &testing::B) {
    benchmark_switch_type(b, false)
}

function benchmark_switch_type(b: &testing::B, predictable: boolean) {
    let a: [any] = [1 as int8, 2 as int16, 3 as int32, 4 as int64, 5 as uint8, 6 as uint16, 7 as uint32, 8 as uint64]
    let mutable n = 0
    let mutable rng = new_rng()
    {
        let mutable i = 0
        while i < b.n {
            rng = rng.next(predictable)
            when a[rng.value() & 7] is {
                int8 => {
                    n += 1
                }
                int16 => {
                    n += 2
                }
                int32 => {
                    n += 3
                }
                int64 => {
                    n += 4
                }
                uint8 => {
                    n += 5
                }
                uint16 => {
                    n += 6
                }
                uint32 => {
                    n += 7
                }
                uint64 => {
                    n += 8
                }
            }
            i += 1
        }
    }
    sink = n
}

export function benchmark_switch_interface_type_predictable(b: &testing::B) {
    benchmark_switch_interface_type(b, true)
}

export function benchmark_switch_interface_type_unpredictable(b: &testing::B) {
    benchmark_switch_interface_type(b, false)
}

export interface SI0 {
    private function si0()
}

export struct ST0 {}

function (ST0).si0() {
}

export interface SI1 {
    private function si1()
}

export struct ST1 {}

function (ST1).si1() {
}

export interface SI2 {
    private function si2()
}

export struct ST2 {}

function (ST2).si2() {
}

export interface SI3 {
    private function si3()
}

export struct ST3 {}

function (ST3).si3() {
}

export interface SI4 {
    private function si4()
}

export struct ST4 {}

function (ST4).si4() {
}

export interface SI5 {
    private function si5()
}

export struct ST5 {}

function (ST5).si5() {
}

export interface SI6 {
    private function si6()
}

export struct ST6 {}

function (ST6).si6() {
}

export interface SI7 {
    private function si7()
}

export struct ST7 {}

function (ST7).si7() {
}

function benchmark_switch_interface_type(b: &testing::B, predictable: boolean) {
    let a: [any] = [ST0 {}, ST1 {}, ST2 {}, ST3 {}, ST4 {}, ST5 {}, ST6 {}, ST7 {}]
    let mutable n = 0
    let mutable rng = new_rng()
    {
        let mutable i = 0
        while i < b.n {
            rng = rng.next(predictable)
            when a[rng.value() & 7] is {
                SI0 => {
                    n += 1
                }
                SI1 => {
                    n += 2
                }
                SI2 => {
                    n += 3
                }
                SI3 => {
                    n += 4
                }
                SI4 => {
                    n += 5
                }
                SI5 => {
                    n += 6
                }
                SI6 => {
                    n += 7
                }
                SI7 => {
                    n += 8
                }
            }
            i += 1
        }
    }
    sink = n
}

// A simple random number generator used to make switches conditionally predictable.
type Rng = uint64

function new_rng() -> Rng {
    return 1
}

function (r: Rng).next(predictable: boolean) -> Rng {
    if predictable {
        return r + 1
    }
    return (bits::rotate_left64(r as uint64, 13) * 0x3c374d) as Rng
}

function (r: Rng).value() -> uint64 {
    return r as uint64
}

//go:noinline
function switch_lookup8(x: integer) -> integer {
    when x is {
        0 => {
            return 1
        }
        1 => {
            return 2
        }
        2 => {
            return 3
        }
        3 => {
            return 5
        }
        4 => {
            return 8
        }
        5 => {
            return 13
        }
        6 => {
            return 21
        }
        7 => {
            return 34
        }
        _ => {
            return 0
        }
    }
}

//go:noinline
function switch_lookup32(x: integer) -> integer {
    when x is {
        0 => {
            return 10
        }
        1 => {
            return 20
        }
        2 => {
            return 30
        }
        3 => {
            return 40
        }
        4 => {
            return 50
        }
        5 => {
            return 60
        }
        6 => {
            return 70
        }
        7 => {
            return 80
        }
        8 => {
            return 90
        }
        9 => {
            return 100
        }
        10 => {
            return 110
        }
        11 => {
            return 120
        }
        12 => {
            return 130
        }
        13 => {
            return 140
        }
        14 => {
            return 150
        }
        15 => {
            return 160
        }
        16 => {
            return 170
        }
        17 => {
            return 180
        }
        18 => {
            return 190
        }
        19 => {
            return 200
        }
        20 => {
            return 210
        }
        21 => {
            return 220
        }
        22 => {
            return 230
        }
        23 => {
            return 240
        }
        24 => {
            return 250
        }
        25 => {
            return 260
        }
        26 => {
            return 270
        }
        27 => {
            return 280
        }
        28 => {
            return 290
        }
        29 => {
            return 300
        }
        30 => {
            return 310
        }
        31 => {
            return 320
        }
        _ => {
            return 0
        }
    }
}

export function benchmark_switch_lookup8_predictable(b: &testing::B) {
    benchmark_switch_lookup8(b, true)
}

export function benchmark_switch_lookup8_unpredictable(b: &testing::B) {
    benchmark_switch_lookup8(b, false)
}

function benchmark_switch_lookup8(b: &testing::B, predictable: boolean) {
    let mutable n = 0
    let mutable rng = new_rng()
    {
        let mutable i = 0
        while i < b.n {
            rng = rng.next(predictable)
            n += switch_lookup8((rng.value() & 7) as integer)
            i += 1
        }
    }
    sink = n
}

export function benchmark_switch_lookup32_predictable(b: &testing::B) {
    benchmark_switch_lookup32(b, true)
}

export function benchmark_switch_lookup32_unpredictable(b: &testing::B) {
    benchmark_switch_lookup32(b, false)
}

function benchmark_switch_lookup32(b: &testing::B, predictable: boolean) {
    let mutable n = 0
    let mutable rng = new_rng()
    {
        let mutable i = 0
        while i < b.n {
            rng = rng.next(predictable)
            n += switch_lookup32((rng.value() & 31) as integer)
            i += 1
        }
    }
    sink = n
}
