// Copyright 2022 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

module main

import fmt
import unsafe

let mutable int_glo: integer

function main() {
    let mutable r = bar(&int_glo)
    fmt::printf("r value is %d", r)
}

function bar(mutable a: &integer) -> integer {
    let mutable p_1 = (unsafe::add((a as unsafe::Pointer), 1 * unsafe::sizeof((1 as integer))) as (&integer))
    if *p_1 == 10 {
        fmt::println("its value is 10")
    }
    return *p_1
}
