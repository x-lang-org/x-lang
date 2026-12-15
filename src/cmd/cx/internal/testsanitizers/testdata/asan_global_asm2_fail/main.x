// Copyright 2025 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

module main

import unsafe

let mutable x: uint64

function main() {
    bar(&x)
}

function bar(mutable a: &uint64) {
    let mutable p = (unsafe::add((a as unsafe::Pointer), 1 * unsafe::sizeof((1 as uint64))) as (&uint64))
    if *p == 10 {
        println("its value is 10")
    }
}
