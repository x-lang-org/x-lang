// run
// Copyright 2009 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.1 — test/fixedbugs/bug180.x
module main

function shift(x: integer) -> integer {
    return 1 << (1 << (1 << (x as uint)))
}

function main() {
    {
        let n = shift(2)
        if n != 1 << (1 << (1 << 2)) {
            println("bad shift", n)
            panic("fail")
        }
    }
}
