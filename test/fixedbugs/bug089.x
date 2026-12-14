// compile
// Copyright 2009 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.1 — test/fixedbugs/bug089.x
module main

export interface I1 {}

export interface I2 {
    private function pr()
}

extern function e() -> I1

let mutable i1: I1

let mutable i2: I2

function main() {
    i2 = assert_as<I2>(e())
}
