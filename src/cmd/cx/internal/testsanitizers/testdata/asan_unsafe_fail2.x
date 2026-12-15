// Copyright 2022 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

module main

import fmt
import unsafe

function main() {
    let mutable a = 1
    let mutable b = 2
    let mutable c = add(a, b)
    let mutable d = a + b
    fmt::println(c, d)
}

//x:noinline
function add(mutable a1: integer, mutable b1: integer) -> integer {
    let mutable ret: integer = 0
    let mutable p_1: &integer = (unsafe::add(((&ret) as unsafe::Pointer), 1 * unsafe::sizeof((1 as integer))) as (&integer))
    *p_1 = 123
    ret = a1 + b1
    return ret
}
