// Copyright 2022 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

module main

import "C" as c
import fmt
import unsafe

let mutable c_intv: C::Int

function main() {
    let mutable r = C::test((((&c_intv) as unsafe::Pointer) as (&C::Int)))
    fmt::printf("r value is %d", r)
}
