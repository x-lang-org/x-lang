// errorcheck
// Check flagging of invalid conversion of constant to float32/float64 near min/max boundaries.
// Copyright 2014 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.1 — test/float_lit3.x
module main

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

let x: [any] = [
    (MAX32 + ULP32 / 2 - 1) as float32, (MAX32 + ULP32 / 2 - TWO128 / TWO256) as float32,
    (MAX32 + ULP32 / 2) as float32, (-MAX32 - ULP32 / 2 + 1) as float32,
    (-MAX32 - ULP32 / 2 + TWO128 / TWO256) as float32, (-MAX32 - ULP32 / 2) as float32,
    (MAX64 + ULP64 / 2 - TWO1024 / TWO256) as float, (MAX64 + ULP64 / 2 - 1) as float,
    (MAX64 + ULP64 / 2) as float, (-MAX64 - ULP64 / 2 + TWO1024 / TWO256) as float,
    (-MAX64 - ULP64 / 2 + 1) as float, (-MAX64 - ULP64 / 2) as float
]
