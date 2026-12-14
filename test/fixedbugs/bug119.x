// run
// Copyright 2009 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.1 — test/fixedbugs/bug119.x
module main

function foo(a: [integer]) -> integer {
    return a[0]
}

function main() {
    let a = &[12]
    {
        let x = (*a)[0]
        if x != 12 {
            panic(2)
        }
    }
    {
        let x = foo(*a)
        if x != 12 {
            panic(3)
        }
    }
}
