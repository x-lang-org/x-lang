// errorcheck
// Copyright 2019 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.1 — test/fixedbugs/issue33460.x
module p

const ZERO = 0

const ONE = 1

const TWO = 2

const THREE = 3

const III: integer = 0x3

function f(v: integer) {
    when v is {
        ZERO | ONE => {
        }
        TWO | ONE => {
        }
        THREE => {
        }
        3 => {
        }
        III => {
        }
    }
}

const B = "b"
