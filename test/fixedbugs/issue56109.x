// compile
// Copyright 2022 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.1 — test/fixedbugs/issue56109.x
module main

import math

function main() {
    let f = function(p: boolean) {
        if p {
            println("hi")
        }
    }
    concurrently { f(true or math::sqrt(2) > 1) }
}
