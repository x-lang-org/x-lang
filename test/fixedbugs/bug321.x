// run
// Copyright 2011 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// Troublesome floating point constants. Issue 1463.

// X 0.0.1 — test/fixedbugs/bug321.x
module main

import fmt

function check(test: string, got: float, want: float) -> boolean {
    if got != want {
        fmt::println(test, "got", got, "want", want)
        return false
    }
    return true
}

function main() {
    let mutable good = true
    good = good and check("2.2250738585072012e-308", 2.2250738585072012e-308, 2.2250738585072014e-308)
    good = good and check("2.2250738585072011e-308", 2.2250738585072011e-308, 2.225073858507201e-308)
    if not good {
        panic("fail")
    }
}
