// run
// Copyright 2019 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.1 — test/fixedbugs/issue31546.x
module main

import reflect

let x = struct { a: integer, _integer: integer, c: integer } { a: 1, _integer: 2, c: 3 }

function main() {
    {
        let i = reflect::value_of(x).field(1).int()
        if i != 0 {
            println("got", i, "want", 0)
            panic("fail")
        }
    }
}
