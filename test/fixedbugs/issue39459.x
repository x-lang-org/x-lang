// compile
// Copyright 2020 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.1 — test/fixedbugs/issue39459.x
module p

export struct T {
    a: integer,
    b: integer,
    c: integer,
    d: integer,
    e: integer,
    f: integer,
}

function f(x: any, mutable p: &integer) {
    _ = *p
    when x is {
        &T as x => {
            *x = T {}
            *p = 0
            *x = T {}
        }
    }
}
