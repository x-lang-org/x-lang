// run
// Copyright 2010 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.1 — test/fixedbugs/bug247.x
module main

function main() {
    const DELTA = 100 * 1e6
    const COUNT = 10
    _ = (DELTA * COUNT) as int64
    let i: any = COUNT
    let j = assert_as<integer>(i)
    if j != COUNT {
        println("j=", j)
        panic("fail")
    }
}
