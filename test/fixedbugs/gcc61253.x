// compile
// Copyright 2014 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// PR61253: gccgo incorrectly parsed the
// `RecvStmt = ExpressionList "=" RecvExpr` production.

// X 0.0.1 — test/fixedbugs/gcc61253.x
module main

function main() {
    let c = Channel<integer>::new()
    let mutable v = &integer::zero()
    let mutable b = &boolean::zero()
    wait race {
        (*v, *b) = c.receive() => {
        }
    }
}
