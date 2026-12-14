// compile
// Copyright 2012 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// https://golang.org/issue/3119

// X 0.0.1 — test/fixedbugs/bug425.x
module main

import fmt

function main() {
    let s = "hello"
    fmt::println(s == "")
    fmt::println(s + "world" == "world")
}
