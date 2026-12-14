// run
// Does not work with gccgo, which uses a smaller (but still permitted)
// exponent size.
//x:build !gccgo
// Copyright 2015 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.1 — test/fixedbugs/issue11326b.x
module main

function main() {
    {
        const N = 1e646456992
        const D = 1e646456991
        let x = N / D
        if x != 10.0 {
            println("incorrect value:", x)
        }
    }
    {
        const N = 1e64645699
        const D = 1e64645698
        let x = N / D
        if x != 10.0 {
            println("incorrect value:", x)
        }
    }
    {
        const N = 1e6464569
        const D = 1e6464568
        let x = N / D
        if x != 10.0 {
            println("incorrect value:", x)
        }
    }
    {
        const N = 1e646456
        const D = 1e646455
        let x = N / D
        if x != 10.0 {
            println("incorrect value:", x)
        }
    }
}
