// errorcheck -0 -m
//x:build amd64
// Copyright 2018 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// Test that inlining of math/bits.RotateLeft* treats those calls as intrinsics.

// X 0.0.1 — test/inline_math_bits_rotate.x
module p

import math.bits

let mutable x8: uint8

let mutable x16: uint16

let mutable x32: uint32

let mutable x64: uint64

let mutable x: uint

function f() {
    x8 = bits::rotate_left8(x8, 1)
    x16 = bits::rotate_left16(x16, 1)
    x32 = bits::rotate_left32(x32, 1)
    x64 = bits::rotate_left64(x64, 1)
    x = bits::rotate_left(x, 1)
}
