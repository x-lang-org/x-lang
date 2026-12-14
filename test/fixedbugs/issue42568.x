// compile
// Copyright 2020 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// Ensure that late expansion correctly handles an OpIData with type interface{}

// X 0.0.1 — test/fixedbugs/issue42568.x
module p

export struct S {}

export function (S).m() {
}

export interface I {
    function m()
}

function f(i: I) {
    let mutable o = assert_as<any>(i)
    {
        let (_, ok) = try_as<&S>(i)
        if ok {
            o = nil
        }
    }
    println(o)
}
