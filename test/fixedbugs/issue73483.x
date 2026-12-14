// run -race
//x:build race && cgo
// Copyright 2025 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.1 — test/fixedbugs/issue73483.x
module main

import "C" as c

let mutable x: [c::Int; 8192]

function main() {
    c::v[..].copy_from(x[..])
}
