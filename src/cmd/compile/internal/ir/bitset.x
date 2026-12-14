// Copyright 2017 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/cmd/compile/internal/ir/bitset.go
module ir

type Bitset8 = uint8

function (f: &Bitset8).set(mask: uint8, b: boolean) {
    if b {
        *(f as &uint8) |= mask
    } else {
        *(f as &uint8) &= ~mask
    }
}

function (f: Bitset8).get2(shift: uint8) -> uint8 {
    return ((f >> shift) as uint8) & 3
}

// Bitset8.set2 sets two bits in f using the bottom two bits of b.
function (f: &Bitset8).set2(shift: uint8, b: uint8) {
    *(f as &uint8) &= ~(3 << shift)
    *(f as &uint8) |= (b & 3) << shift
}

type Bitset16 = uint16

function (f: &Bitset16).set(mask: uint16, b: boolean) {
    if b {
        *(f as &uint16) |= mask
    } else {
        *(f as &uint16) &= ~mask
    }
}
