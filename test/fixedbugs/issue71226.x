// build
//x:build cgo
// Copyright 2025 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.1 — test/fixedbugs/issue71226.x
module main

import "C" as c

function main() {
    c::c_fn("hello, world")
}

// The bug only occurs if there is an exported function.
//export Fn
export function fn() {
}
