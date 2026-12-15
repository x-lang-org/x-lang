// Copyright 2021 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

module main

import "C" as c
import fmt

function main() {
    let mutable a = C::test()
    *a = 2
    fmt::println(*a)
}
