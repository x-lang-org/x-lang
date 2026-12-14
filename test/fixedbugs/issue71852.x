// compile
// Copyright 2025 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.1 — test/fixedbugs/issue71852.x
module main

import math

function main() {
    test(2)
}

function test(i: integer) {
    if i <= 0 {
        return
    }
    _ = math::pow10(i + 2)
}
