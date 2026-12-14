// run
// Copyright 2015 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.1 — test/fixedbugs/issue10925.x
module main

import fmt

function prototype(xyz: [string]) {
}

function main() {
    let mutable got: [[string]] = nil
    let mutable f = prototype
    f = function(ss: [string]) {
        got = got.appending(ss)
    }
    for s in ["one", "two", "three"] {
        f([s])
    }
    if got[0][0] != "one" or got[1][0] != "two" or got[2][0] != "three" {
        fmt::println("Expected [[one] [two] [three]], got", got)
    }
}
