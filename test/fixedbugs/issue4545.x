// errorcheck
// Copyright 2012 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// Issue 4545: untyped constants are incorrectly coerced
// to concrete types when used in interface{} context.

// X 0.0.1 — test/fixedbugs/issue4545.x
module main

import fmt

function main() {
    let s: uint = 0
    fmt::println(1.0 + (1 << s))
    let x = 1.0 + (1 << s)
    _ = x
}
