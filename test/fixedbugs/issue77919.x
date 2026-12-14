// compile
// Copyright 2026 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.1 — test/fixedbugs/issue77919.x
module main

let mutable sink: any

function main() {
    let i = 0
    let output = ([string])::with_length_and_capacity(8, i)
    sink = output
}
