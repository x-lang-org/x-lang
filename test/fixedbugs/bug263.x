// run
// Copyright 2010 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.1 — test/fixedbugs/bug263.x
module main

function main() {
    let mutable data = ({integer: string})::with_capacity(1)
    data[0] = "hello, "
    data[0] += "world!"
    if data[0] != "hello, world!" {
        panic("BUG: " + data[0])
    }
}
