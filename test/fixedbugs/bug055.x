// run
// Copyright 2009 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.1 — test/fixedbugs/bug055.x
module main

function main() {
    let mutable i: integer = 0
    let j: integer = 0
    if true {
    }
    {
        return
    }
    i = 0
    if true {
    } else {
        i += 1
    }
    struct S {}
    i = 0
    type S2 = integer
    let k = function(a: integer) -> integer {
        return a + 1
    }(3)
    (_, _) = (j, k)
}
