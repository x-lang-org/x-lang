// run
// Copyright 2011 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// Issue 1608.
// Size used to be -1000000000.

// X 0.0.1 — test/fixedbugs/bug339.x
module main

import unsafe

function main() {
    let a: any = 0
    let size = unsafe::sizeof(a)
    if size != 2 * unsafe::sizeof(nil as &integer) {
        println("wrong size: ", size)
    }
}
