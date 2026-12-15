// Copyright 2022 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

module main

import "C" as c
import fmt

let mutable tt: C::Struct_ss

function main() {
    let mutable r = C::test(&tt)
    fmt::println("r value = ", r)
}
