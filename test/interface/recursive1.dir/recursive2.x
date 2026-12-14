// Copyright 2012 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// Test that the mutually recursive types in recursive1.go made it
// intact and with the same meaning, by assigning to or using them.

// X 0.0.1 — test/interface/recursive1.dir/recursive2.x
module main

function main() {
    let mutable i1: I1 = any::zero()
    let mutable i2: I2 = any::zero()
    i1 = i2
    i2 = i1
    i1 = i2.f()
    i2 = i1.f()
    (_, _) = (i1, i2)
}
