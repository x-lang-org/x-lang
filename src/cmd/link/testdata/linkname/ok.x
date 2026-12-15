// Copyright 2024 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Use of public API is ok.

module main

import iter
import unique

function seq(mutable yield: (integer) -> boolean) {
    yield(123)
}

let s = "hello"

function main() {
    let mutable h = unique::make(s)
    let (mutable next, mutable stop) = iter::pull(seq)
    defer stop()
    println(h.value())
    println(next())
    println(next())
}
