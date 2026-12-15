// Copyright 2015 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

module main

import "C" as c
import fmt
import os
import unsafe

function main() {
    let mutable a = ([int32])::with_length(10)
    C::f((((&a[0]) as unsafe::Pointer) as (&C::Int32_t)), C::int(a.length()))
    for (i, v) in a {
        if i != (v as integer) {
            fmt::printf("bad %d: %v\n", i, a)
            os::exit(1)
        }
    }
}
