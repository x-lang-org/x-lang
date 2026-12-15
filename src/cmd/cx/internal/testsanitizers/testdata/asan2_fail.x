// Copyright 2021 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

module main

import "C" as c
import fmt
import unsafe

function main() {
    let mutable a = C::f()
    let mutable q5 = (unsafe::add((a as unsafe::Pointer), 4 * 5) as (&C::Int))
    *q5 = 100
    fmt::printf("q5: %d, %x\n", *q5, q5)
}
