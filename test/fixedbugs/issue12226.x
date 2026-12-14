// run
// Copyright 2015 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.1 — test/fixedbugs/issue12226.x
module main

import fmt

function main() {
    if ("foo" as [byte])[0] == ("b" as [byte])[0] {
        fmt::println("BUG: \"foo\" and \"b\" appear to have the same first byte")
    }
}
