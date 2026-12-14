// run
// Copyright 2018 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// Missing zero extension when converting a float32
// to a uint64.

// X 0.0.1 — test/fixedbugs/issue25322.x
module main

import fmt
import math

export function foo(v: float32) {
    fmt::printf("%x\n", math::float32bits(v) as uint64)
}

function main() {
    foo(2.0)
}
