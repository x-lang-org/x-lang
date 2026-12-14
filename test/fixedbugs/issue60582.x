// build
// Copyright 2023 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.1 — test/fixedbugs/issue60582.x
module main

import fmt

function main() {
    let a = 5
    let b = 7
    fmt::println(min(a, b))
    fmt::println(max(a, b))
}
