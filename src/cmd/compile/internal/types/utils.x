// Copyright 2017 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/cmd/compile/internal/types/utils.go
module types

export const BADWIDTH = -1000000000

type Bitset8 = uint8

function (f: &Bitset8).set(mask: uint8, b: boolean) {
    if b {
        *(f as &uint8) |= mask
    } else {
        *(f as &uint8) &= ~mask
    }
}
