// Copyright 2020 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

//x:build riscv64
// +build riscv64

module testbranch

import testing

extern function test_beqz(mutable a: int64) -> boolean

extern function test_bge(mutable a: int64, mutable b: int64) -> boolean

extern function test_bgeu(mutable a: int64, mutable b: int64) -> boolean

extern function test_bgez(mutable a: int64) -> boolean

extern function test_bgt(mutable a: int64, mutable b: int64) -> boolean

extern function test_bgtu(mutable a: int64, mutable b: int64) -> boolean

extern function test_bgtz(mutable a: int64) -> boolean

extern function test_ble(mutable a: int64, mutable b: int64) -> boolean

extern function test_bleu(mutable a: int64, mutable b: int64) -> boolean

extern function test_blez(mutable a: int64) -> boolean

extern function test_blt(mutable a: int64, mutable b: int64) -> boolean

extern function test_bltu(mutable a: int64, mutable b: int64) -> boolean

extern function test_bltz(mutable a: int64) -> boolean

extern function test_bnez(mutable a: int64) -> boolean

function test_go_bge(mutable a: int64, mutable b: int64) -> boolean {
    return a >= b
}

function test_go_bgeu(mutable a: int64, mutable b: int64) -> boolean {
    return (a as uint64) >= (b as uint64)
}

function test_go_bgt(mutable a: int64, mutable b: int64) -> boolean {
    return a > b
}

function test_go_bgtu(mutable a: int64, mutable b: int64) -> boolean {
    return (a as uint64) > (b as uint64)
}

function test_go_ble(mutable a: int64, mutable b: int64) -> boolean {
    return a <= b
}

function test_go_bleu(mutable a: int64, mutable b: int64) -> boolean {
    return (a as uint64) <= (b as uint64)
}

function test_go_blt(mutable a: int64, mutable b: int64) -> boolean {
    return a < b
}

function test_go_bltu(mutable a: int64, mutable b: int64) -> boolean {
    return (a as uint64) < (b as uint64)
}

export function test_branch_condition(mutable t: &testing::T) {
    let mutable tests = ([struct { ins: string, a: int64, b: int64, fn: (a: int64, b: int64) -> boolean, go_fn: (a: int64, b: int64) -> boolean, want: boolean }]) { struct { ins: string, a: int64, b: int64, fn: (a: int64, b: int64) -> boolean, go_fn: (a: int64, b: int64) -> boolean, want: boolean } { ins: "BGE", a: 0, b: 1, fn: test_bge, go_fn: test_go_bge, want: false }, struct { ins: string, a: int64, b: int64, fn: (a: int64, b: int64) -> boolean, go_fn: (a: int64, b: int64) -> boolean, want: boolean } { ins: "BGE", a: 0, b: 0, fn: test_bge, go_fn: test_go_bge, want: true }, struct { ins: string, a: int64, b: int64, fn: (a: int64, b: int64) -> boolean, go_fn: (a: int64, b: int64) -> boolean, want: boolean } { ins: "BGE", a: 0, b: -1, fn: test_bge, go_fn: test_go_bge, want: true }, struct { ins: string, a: int64, b: int64, fn: (a: int64, b: int64) -> boolean, go_fn: (a: int64, b: int64) -> boolean, want: boolean } { ins: "BGE", a: -1, b: 0, fn: test_bge, go_fn: test_go_bge, want: false }, struct { ins: string, a: int64, b: int64, fn: (a: int64, b: int64) -> boolean, go_fn: (a: int64, b: int64) -> boolean, want: boolean } { ins: "BGE", a: 1, b: 0, fn: test_bge, go_fn: test_go_bge, want: true }, struct { ins: string, a: int64, b: int64, fn: (a: int64, b: int64) -> boolean, go_fn: (a: int64, b: int64) -> boolean, want: boolean } { ins: "BGEU", a: 0, b: 1, fn: test_bgeu, go_fn: test_go_bgeu, want: false }, struct { ins: string, a: int64, b: int64, fn: (a: int64, b: int64) -> boolean, go_fn: (a: int64, b: int64) -> boolean, want: boolean } { ins: "BGEU", a: 0, b: 0, fn: test_bgeu, go_fn: test_go_bgeu, want: true }, struct { ins: string, a: int64, b: int64, fn: (a: int64, b: int64) -> boolean, go_fn: (a: int64, b: int64) -> boolean, want: boolean } { ins: "BGEU", a: 0, b: -1, fn: test_bgeu, go_fn: test_go_bgeu, want: false }, struct { ins: string, a: int64, b: int64, fn: (a: int64, b: int64) -> boolean, go_fn: (a: int64, b: int64) -> boolean, want: boolean } { ins: "BGEU", a: -1, b: 0, fn: test_bgeu, go_fn: test_go_bgeu, want: true }, struct { ins: string, a: int64, b: int64, fn: (a: int64, b: int64) -> boolean, go_fn: (a: int64, b: int64) -> boolean, want: boolean } { ins: "BGEU", a: 1, b: 0, fn: test_bgeu, go_fn: test_go_bgeu, want: true }, struct { ins: string, a: int64, b: int64, fn: (a: int64, b: int64) -> boolean, go_fn: (a: int64, b: int64) -> boolean, want: boolean } { ins: "BGT", a: 0, b: 1, fn: test_bgt, go_fn: test_go_bgt, want: false }, struct { ins: string, a: int64, b: int64, fn: (a: int64, b: int64) -> boolean, go_fn: (a: int64, b: int64) -> boolean, want: boolean } { ins: "BGT", a: 0, b: 0, fn: test_bgt, go_fn: test_go_bgt, want: false }, struct { ins: string, a: int64, b: int64, fn: (a: int64, b: int64) -> boolean, go_fn: (a: int64, b: int64) -> boolean, want: boolean } { ins: "BGT", a: 0, b: -1, fn: test_bgt, go_fn: test_go_bgt, want: true }, struct { ins: string, a: int64, b: int64, fn: (a: int64, b: int64) -> boolean, go_fn: (a: int64, b: int64) -> boolean, want: boolean } { ins: "BGT", a: -1, b: 0, fn: test_bgt, go_fn: test_go_bgt, want: false }, struct { ins: string, a: int64, b: int64, fn: (a: int64, b: int64) -> boolean, go_fn: (a: int64, b: int64) -> boolean, want: boolean } { ins: "BGT", a: 1, b: 0, fn: test_bgt, go_fn: test_go_bgt, want: true }, struct { ins: string, a: int64, b: int64, fn: (a: int64, b: int64) -> boolean, go_fn: (a: int64, b: int64) -> boolean, want: boolean } { ins: "BGTU", a: 0, b: 1, fn: test_bgtu, go_fn: test_go_bgtu, want: false }, struct { ins: string, a: int64, b: int64, fn: (a: int64, b: int64) -> boolean, go_fn: (a: int64, b: int64) -> boolean, want: boolean } { ins: "BGTU", a: 0, b: 0, fn: test_bgtu, go_fn: test_go_bgtu, want: false }, struct { ins: string, a: int64, b: int64, fn: (a: int64, b: int64) -> boolean, go_fn: (a: int64, b: int64) -> boolean, want: boolean } { ins: "BGTU", a: 0, b: -1, fn: test_bgtu, go_fn: test_go_bgtu, want: false }, struct { ins: string, a: int64, b: int64, fn: (a: int64, b: int64) -> boolean, go_fn: (a: int64, b: int64) -> boolean, want: boolean } { ins: "BGTU", a: -1, b: 0, fn: test_bgtu, go_fn: test_go_bgtu, want: true }, struct { ins: string, a: int64, b: int64, fn: (a: int64, b: int64) -> boolean, go_fn: (a: int64, b: int64) -> boolean, want: boolean } { ins: "BGTU", a: 1, b: 0, fn: test_bgtu, go_fn: test_go_bgtu, want: true }, struct { ins: string, a: int64, b: int64, fn: (a: int64, b: int64) -> boolean, go_fn: (a: int64, b: int64) -> boolean, want: boolean } { ins: "BLE", a: 0, b: 1, fn: test_ble, go_fn: test_go_ble, want: true }, struct { ins: string, a: int64, b: int64, fn: (a: int64, b: int64) -> boolean, go_fn: (a: int64, b: int64) -> boolean, want: boolean } { ins: "BLE", a: 0, b: 0, fn: test_ble, go_fn: test_go_ble, want: true }, struct { ins: string, a: int64, b: int64, fn: (a: int64, b: int64) -> boolean, go_fn: (a: int64, b: int64) -> boolean, want: boolean } { ins: "BLE", a: 0, b: -1, fn: test_ble, go_fn: test_go_ble, want: false }, struct { ins: string, a: int64, b: int64, fn: (a: int64, b: int64) -> boolean, go_fn: (a: int64, b: int64) -> boolean, want: boolean } { ins: "BLE", a: -1, b: 0, fn: test_ble, go_fn: test_go_ble, want: true }, struct { ins: string, a: int64, b: int64, fn: (a: int64, b: int64) -> boolean, go_fn: (a: int64, b: int64) -> boolean, want: boolean } { ins: "BLE", a: 1, b: 0, fn: test_ble, go_fn: test_go_ble, want: false }, struct { ins: string, a: int64, b: int64, fn: (a: int64, b: int64) -> boolean, go_fn: (a: int64, b: int64) -> boolean, want: boolean } { ins: "BLEU", a: 0, b: 1, fn: test_bleu, go_fn: test_go_bleu, want: true }, struct { ins: string, a: int64, b: int64, fn: (a: int64, b: int64) -> boolean, go_fn: (a: int64, b: int64) -> boolean, want: boolean } { ins: "BLEU", a: 0, b: 0, fn: test_bleu, go_fn: test_go_bleu, want: true }, struct { ins: string, a: int64, b: int64, fn: (a: int64, b: int64) -> boolean, go_fn: (a: int64, b: int64) -> boolean, want: boolean } { ins: "BLEU", a: 0, b: -1, fn: test_bleu, go_fn: test_go_bleu, want: true }, struct { ins: string, a: int64, b: int64, fn: (a: int64, b: int64) -> boolean, go_fn: (a: int64, b: int64) -> boolean, want: boolean } { ins: "BLEU", a: -1, b: 0, fn: test_bleu, go_fn: test_go_bleu, want: false }, struct { ins: string, a: int64, b: int64, fn: (a: int64, b: int64) -> boolean, go_fn: (a: int64, b: int64) -> boolean, want: boolean } { ins: "BLEU", a: 1, b: 0, fn: test_bleu, go_fn: test_go_bleu, want: false }, struct { ins: string, a: int64, b: int64, fn: (a: int64, b: int64) -> boolean, go_fn: (a: int64, b: int64) -> boolean, want: boolean } { ins: "BLT", a: 0, b: 1, fn: test_blt, go_fn: test_go_blt, want: true }, struct { ins: string, a: int64, b: int64, fn: (a: int64, b: int64) -> boolean, go_fn: (a: int64, b: int64) -> boolean, want: boolean } { ins: "BLT", a: 0, b: 0, fn: test_blt, go_fn: test_go_blt, want: false }, struct { ins: string, a: int64, b: int64, fn: (a: int64, b: int64) -> boolean, go_fn: (a: int64, b: int64) -> boolean, want: boolean } { ins: "BLT", a: 0, b: -1, fn: test_blt, go_fn: test_go_blt, want: false }, struct { ins: string, a: int64, b: int64, fn: (a: int64, b: int64) -> boolean, go_fn: (a: int64, b: int64) -> boolean, want: boolean } { ins: "BLT", a: -1, b: 0, fn: test_blt, go_fn: test_go_blt, want: true }, struct { ins: string, a: int64, b: int64, fn: (a: int64, b: int64) -> boolean, go_fn: (a: int64, b: int64) -> boolean, want: boolean } { ins: "BLT", a: 1, b: 0, fn: test_blt, go_fn: test_go_blt, want: false }, struct { ins: string, a: int64, b: int64, fn: (a: int64, b: int64) -> boolean, go_fn: (a: int64, b: int64) -> boolean, want: boolean } { ins: "BLTU", a: 0, b: 1, fn: test_bltu, go_fn: test_go_bltu, want: true }, struct { ins: string, a: int64, b: int64, fn: (a: int64, b: int64) -> boolean, go_fn: (a: int64, b: int64) -> boolean, want: boolean } { ins: "BLTU", a: 0, b: 0, fn: test_bltu, go_fn: test_go_bltu, want: false }, struct { ins: string, a: int64, b: int64, fn: (a: int64, b: int64) -> boolean, go_fn: (a: int64, b: int64) -> boolean, want: boolean } { ins: "BLTU", a: 0, b: -1, fn: test_bltu, go_fn: test_go_bltu, want: true }, struct { ins: string, a: int64, b: int64, fn: (a: int64, b: int64) -> boolean, go_fn: (a: int64, b: int64) -> boolean, want: boolean } { ins: "BLTU", a: -1, b: 0, fn: test_bltu, go_fn: test_go_bltu, want: false }, struct { ins: string, a: int64, b: int64, fn: (a: int64, b: int64) -> boolean, go_fn: (a: int64, b: int64) -> boolean, want: boolean } { ins: "BLTU", a: 1, b: 0, fn: test_bltu, go_fn: test_go_bltu, want: false } }
    for test in tests {
        t.run(test.ins, function(mutable t_1: &testing::T) {
            {
                let mutable got = test.fn(test.a, test.b)
                if got != test.want {
                    t_1.errorf("Assembly %v %v, %v = %v, want %v", test.ins, test.a, test.b, got, test.want)
                }
            }
            {
                let mutable got_1 = test.go_fn(test.a, test.b)
                if got_1 != test.want {
                    t_1.errorf("Go %v %v, %v = %v, want %v", test.ins, test.a, test.b, got_1, test.want)
                }
            }
        })
    }
}

export function test_branch_zero(mutable t: &testing::T) {
    let mutable tests = ([struct { ins: string, a: int64, fn: (a: int64) -> boolean, want: boolean }]) { struct { ins: string, a: int64, fn: (a: int64) -> boolean, want: boolean } { ins: "BEQZ", a: -1, fn: test_beqz, want: false }, struct { ins: string, a: int64, fn: (a: int64) -> boolean, want: boolean } { ins: "BEQZ", a: 0, fn: test_beqz, want: true }, struct { ins: string, a: int64, fn: (a: int64) -> boolean, want: boolean } { ins: "BEQZ", a: 1, fn: test_beqz, want: false }, struct { ins: string, a: int64, fn: (a: int64) -> boolean, want: boolean } { ins: "BGEZ", a: -1, fn: test_bgez, want: false }, struct { ins: string, a: int64, fn: (a: int64) -> boolean, want: boolean } { ins: "BGEZ", a: 0, fn: test_bgez, want: true }, struct { ins: string, a: int64, fn: (a: int64) -> boolean, want: boolean } { ins: "BGEZ", a: 1, fn: test_bgez, want: true }, struct { ins: string, a: int64, fn: (a: int64) -> boolean, want: boolean } { ins: "BGTZ", a: -1, fn: test_bgtz, want: false }, struct { ins: string, a: int64, fn: (a: int64) -> boolean, want: boolean } { ins: "BGTZ", a: 0, fn: test_bgtz, want: false }, struct { ins: string, a: int64, fn: (a: int64) -> boolean, want: boolean } { ins: "BGTZ", a: 1, fn: test_bgtz, want: true }, struct { ins: string, a: int64, fn: (a: int64) -> boolean, want: boolean } { ins: "BLEZ", a: -1, fn: test_blez, want: true }, struct { ins: string, a: int64, fn: (a: int64) -> boolean, want: boolean } { ins: "BLEZ", a: 0, fn: test_blez, want: true }, struct { ins: string, a: int64, fn: (a: int64) -> boolean, want: boolean } { ins: "BLEZ", a: 1, fn: test_blez, want: false }, struct { ins: string, a: int64, fn: (a: int64) -> boolean, want: boolean } { ins: "BLTZ", a: -1, fn: test_bltz, want: true }, struct { ins: string, a: int64, fn: (a: int64) -> boolean, want: boolean } { ins: "BLTZ", a: 0, fn: test_bltz, want: false }, struct { ins: string, a: int64, fn: (a: int64) -> boolean, want: boolean } { ins: "BLTZ", a: 1, fn: test_bltz, want: false }, struct { ins: string, a: int64, fn: (a: int64) -> boolean, want: boolean } { ins: "BNEZ", a: -1, fn: test_bnez, want: true }, struct { ins: string, a: int64, fn: (a: int64) -> boolean, want: boolean } { ins: "BNEZ", a: 0, fn: test_bnez, want: false }, struct { ins: string, a: int64, fn: (a: int64) -> boolean, want: boolean } { ins: "BNEZ", a: 1, fn: test_bnez, want: true } }
    for test in tests {
        t.run(test.ins, function(mutable t_1: &testing::T) {
            {
                let mutable got = test.fn(test.a)
                if got != test.want {
                    t_1.errorf("%v %v = %v, want %v", test.ins, test.a, got, test.want)
                }
            }
        })
    }
}
