// run
// Copyright 2021 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.1 — test/fixedbugs/issue49665.x
module main

import fmt

let mutable x: any

let mutable y: any

function main() {
    fmt::printf("%T\n%T\n", &x, &y)
}
