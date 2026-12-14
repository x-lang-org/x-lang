// errorcheck
// Copyright 2021 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.1 — test/fixedbugs/issue45913.x
module main

import fmt

function f(s1: string, s2: string) {
    fmt::printf("%s %s", s1, s2)
}

function main() {
    f(([string; 2]) { "a", "b" }...)
}
