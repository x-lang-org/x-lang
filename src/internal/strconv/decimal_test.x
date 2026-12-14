// Copyright 2009 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/internal/strconv/decimal_test.go
module strconv_test

import internal.strconv as .
import testing

struct ShiftTest {
    i: uint64,
    shift: integer,
    out: string,
}

let mutable shifttests: [ShiftTest] = [
    ShiftTest { i: 0, shift: -100, out: "0" }, ShiftTest { i: 0, shift: 100, out: "0" },
    ShiftTest { i: 1, shift: 100, out: "1267650600228229401496703205376" },
    ShiftTest { i: 1, shift: -100, out: "0.00000000000000000000000000000078886090522101180541" + "17285652827862296732064351090230047702789306640625" },
    ShiftTest { i: 12345678, shift: 8, out: "3160493568" },
    ShiftTest { i: 12345678, shift: -8, out: "48225.3046875" },
    ShiftTest { i: 195312, shift: 9, out: "99999744" },
    ShiftTest { i: 1953125, shift: 9, out: "1000000000" }
]

export function test_decimal_shift(mutable t: &testing::T) {
    {
        let mutable i = 0
        while i < shifttests.length() {
            let test = &shifttests[i]
            let d = new_decimal(test.i)
            d.shift(test.shift)
            let s = d.string()
            if s != test.out {
                t.common.errorf("Decimal %v << %v = %v, want %v", test.i, test.shift, s, test.out)
            }
            i += 1
        }
    }
}

struct RoundTest {
    i: uint64,
    nd: integer,
    down: string,
    round: string,
    up: string,
    int: uint64,
}

let mutable roundtests: [RoundTest] = [
    RoundTest { i: 0, nd: 4, down: "0", round: "0", up: "0", int: 0 },
    RoundTest { i: 12344999, nd: 4, down: "12340000", round: "12340000", up: "12350000", int: 12340000 },
    RoundTest { i: 12345000, nd: 4, down: "12340000", round: "12340000", up: "12350000", int: 12340000 },
    RoundTest { i: 12345001, nd: 4, down: "12340000", round: "12350000", up: "12350000", int: 12350000 },
    RoundTest { i: 23454999, nd: 4, down: "23450000", round: "23450000", up: "23460000", int: 23450000 },
    RoundTest { i: 23455000, nd: 4, down: "23450000", round: "23460000", up: "23460000", int: 23460000 },
    RoundTest { i: 23455001, nd: 4, down: "23450000", round: "23460000", up: "23460000", int: 23460000 },
    RoundTest { i: 99994999, nd: 4, down: "99990000", round: "99990000", up: "100000000", int: 99990000 },
    RoundTest { i: 99995000, nd: 4, down: "99990000", round: "100000000", up: "100000000", int: 100000000 },
    RoundTest { i: 99999999, nd: 4, down: "99990000", round: "100000000", up: "100000000", int: 100000000 },
    RoundTest { i: 12994999, nd: 4, down: "12990000", round: "12990000", up: "13000000", int: 12990000 },
    RoundTest { i: 12995000, nd: 4, down: "12990000", round: "13000000", up: "13000000", int: 13000000 },
    RoundTest { i: 12999999, nd: 4, down: "12990000", round: "13000000", up: "13000000", int: 13000000 }
]

export function test_decimal_round(mutable t: &testing::T) {
    {
        let mutable i = 0
        while i < roundtests.length() {
            let test = &roundtests[i]
            let mutable d = new_decimal(test.i)
            d.round_down(test.nd)
            let mutable s = d.string()
            if s != test.down {
                t.common.errorf("Decimal %v RoundDown %d = %v, want %v", test.i, test.nd, s, test.down)
            }
            d = new_decimal(test.i)
            d.round(test.nd)
            s = d.string()
            if s != test.round {
                t.common.errorf("Decimal %v Round %d = %v, want %v", test.i, test.nd, s, test.down)
            }
            d = new_decimal(test.i)
            d.round_up(test.nd)
            s = d.string()
            if s != test.up {
                t.common.errorf("Decimal %v RoundUp %d = %v, want %v", test.i, test.nd, s, test.up)
            }
            i += 1
        }
    }
}

struct RoundIntTest {
    i: uint64,
    shift: integer,
    int: uint64,
}

let roundinttests: [RoundIntTest] = [
    RoundIntTest { i: 0, shift: 100, int: 0 }, RoundIntTest { i: 512, shift: -8, int: 2 },
    RoundIntTest { i: 513, shift: -8, int: 2 }, RoundIntTest { i: 640, shift: -8, int: 2 },
    RoundIntTest { i: 641, shift: -8, int: 3 }, RoundIntTest { i: 384, shift: -8, int: 2 },
    RoundIntTest { i: 385, shift: -8, int: 2 }, RoundIntTest { i: 383, shift: -8, int: 1 },
    RoundIntTest { i: 1, shift: 100, int: (1 << 64) - 1 },
    RoundIntTest { i: 1000, shift: 0, int: 1000 }
]

export function test_decimal_rounded_integer(mutable t: &testing::T) {
    {
        let mutable i = 0
        while i < roundinttests.length() {
            let test = roundinttests[i]
            let d = new_decimal(test.i)
            d.shift(test.shift)
            let int = d.rounded_integer()
            if int != test.int {
                t.common.errorf("Decimal %v >> %v RoundedInteger = %v, want %v", test.i, test.shift, int, test.int)
            }
            i += 1
        }
    }
}
