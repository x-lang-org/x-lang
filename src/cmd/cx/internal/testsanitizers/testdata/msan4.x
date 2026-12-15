// Copyright 2015 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

module main

import "C" as c
import runtime

function main() {
    runtime::mem_profile_rate = 1
    start(100)
}

function start(mutable i: integer) {
    if i == 0 {
        return
    }
    C::poison()
    concurrently { function() {
            C::sleep(1)
        }() }
    start(i - 1)
}

//export Nop
export function nop(_: &C::Char) {
}
