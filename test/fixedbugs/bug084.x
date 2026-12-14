// run
// Copyright 2009 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.1 — test/fixedbugs/bug084.x
module main

export struct Service {
    rpc: [integer; 2],
}

export function (s: &Service).serve(a: int64) {
    if a != 1234 {
        print(a, " not 1234\n")
        panic("fail")
    }
}

let mutable arith: Service

function main() {
    let c = Channel<string>::new()
    let mutable a = &Service {}
    concurrently { a.serve(1234) }
    _ = c
}
