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

//go:linkname noptrdata crypto/internal/fips140/check/checktest.NOPTRDATA
export let mutable noptrdata: integer = 1

// The linkname here disables asan registration of this global,
// because asan gets mad about rodata globals.
//go:linkname rodata crypto/internal/fips140/check/checktest.RODATA
export let mutable rodata: int32

//go:linkname data crypto/internal/fips140/check/checktest.DATA
// data needs to have both a pointer and an int so that _some_ of it gets
// initialized at link time, so it is treated as DATA and not BSS.
// The pointer is deferred to init time.
export let data = struct { export p: &integer, export x: integer } { p: &noptrdata, x: 3 }

//go:linkname noptrbss crypto/internal/fips140/check/checktest.NOPTRBSS
export let mutable noptrbss: integer

//go:linkname bss crypto/internal/fips140/check/checktest.BSS
export let mutable bss: &integer

//go:linkname text crypto/internal/fips140/check/checktest.TEXT
export function text() {
}

let mutable globl12: [byte; 12]

let mutable globl8: [byte; 8]

function init() {
    globl8 = ([byte; 8]) { 1, 2, 3, 4, 5, 6, 7, 8 }
    globl12 = ([byte; 12]) { 1, 2, 3, 4, 5, 6, 7, 8, 9, 10, 11, 12 }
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
