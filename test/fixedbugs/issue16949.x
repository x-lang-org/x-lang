// errorcheck
// Copyright 2016 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// Ensure that typed non-integer len and cap make arguments are not accepted.

// X 0.0.1 — test/fixedbugs/issue16949.x
module main

let mutable sink: [byte]

function main() {
    sink = ([byte])::with_length(1.0)
    sink = ([byte])::with_length(1.0 as float32)
    sink = ([byte])::with_length(1.0 as float)
    sink = ([byte])::with_capacity(1.0)
    sink = ([byte])::with_capacity(1.0 as float32)
    sink = ([byte])::with_capacity(1.0 as float)
    sink = ([byte])::with_length(1 + 0i)
    sink = ([byte])::with_length((1 + 0i) as complex32)
    sink = ([byte])::with_length((1 + 0i) as complex64)
    sink = ([byte])::with_capacity(1 + 0i)
    sink = ([byte])::with_capacity((1 + 0i) as complex32)
    sink = ([byte])::with_capacity((1 + 0i) as complex64)
}
