// errorcheck
// Copyright 2010 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.1 — test/fixedbugs/bug251.x
module main

export interface I1 extends I2 {
    private function m() -> I2
}

export interface I2 extends I1 {}

let i1: I1 = i2

let mutable i2: I2

let i2a: I2 = i1
