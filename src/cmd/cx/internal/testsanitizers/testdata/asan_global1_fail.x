// Copyright 2022 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

module main

import "C" as c
import fmt

let mutable c_int_array: [C::Int; 2]

function main() {
    let mutable r = C::test(&c_int_array[0])
    fmt::println("r value = ", r)
}
