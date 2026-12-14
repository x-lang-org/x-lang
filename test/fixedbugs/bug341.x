// run
// Copyright 2011 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// Used to panic because 8g was generating incorrect
// code for converting a negative float to a uint64.

// X 0.0.1 — test/fixedbugs/bug341.x
module main

function main() {
    let x: float32 = -2.5
    _ = x as uint64
    _ = 0 as float32
}
