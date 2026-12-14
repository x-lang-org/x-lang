// compile
// Copyright 2016 The Go Authors.  All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.1 — test/fixedbugs/issue15084.x
module x

export struct T {
    i: integer,
    e: any,
}

export function (t: &T).f() -> boolean {
    if t.i != 0 {
        return false
    }
    let (_, ok) = try_as<string>(t.e)
    return ok
}

let mutable x: integer

function g(mutable t: &T) {
    if t.f() or true {
        if t.f() {
            x = 0
        }
    }
}
