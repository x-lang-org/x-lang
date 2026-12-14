// Copyright 2024 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// Package checktest defines some code and data for use in
// the crypto/internal/fips140/check test.

// Translated from go1.27.5 src/crypto/internal/fips140/check/checktest/test.go
module checktest

import crypto.internal.fips140.check as _
import runtime
import unsafe as _

export let mutable noptrdata: integer = 1

// The linkname here disables asan registration of this global,
// because asan gets mad about rodata globals.
//go:linkname RODATA crypto/internal/fips140/check/checktest.RODATA
export let mutable rodata: int32 = 0

// data needs to have both a pointer and an int so that _some_ of it gets
// initialized at link time, so it is treated as DATA and not BSS.
// The pointer is deferred to init time.
export let data = struct { export p: &integer, export x: integer } { p: &noptrdata, x: 3 }

export let mutable noptrbss: integer = 0

export let mutable bss: &integer = nil

export function text() {
}

let mutable globl12: [byte; 12] = ([byte; 12])::zero()

let mutable globl8: [byte; 8] = ([byte; 8])::zero()

function init() {
    globl8 = [1, 2, 3, 4, 5, 6, 7, 8]
    globl12 = [1, 2, 3, 4, 5, 6, 7, 8, 9, 10, 11, 12]
    runtime::gosched()
    let mutable sum = 0 as byte
    for x in globl12 {
        sum += x
    }
    if sum != 78 {
        panic("globl12 did not sum properly")
    }
    sum = 0 as byte
    for x in globl8 {
        sum += x
    }
    if sum != 36 {
        panic("globl8 did not sum properly")
    }
}
