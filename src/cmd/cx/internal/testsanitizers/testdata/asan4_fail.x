// Copyright 2021 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

module main

import "C" as c

function main() {
    let mutable c_int_array_1: [C::Int; 2] = ([C::Int; 2])::zero()
    C::test(&c_int_array_1[0])
}
