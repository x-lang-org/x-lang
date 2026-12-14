// run
// Copyright 2017 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// The compiler was panicking on the wrong line number, where
// the panic was occurring in an inlined call.

// X 0.0.1 — test/fixedbugs/issue22083.x
module main

import runtime.debug
import strings

export struct Wrapper {
    a: [integer],
}

export function (w: Wrapper).get(i: integer) -> integer {
    return w.a[i]
}

function main() {
    defer function() {
        let e = recover()
        if e == nil {
            panic("bounds check didn't fail")
        }
        let stk = debug::stack() as string
        if not strings::contains(stk, "issue22083.go:40") {
            panic("wrong stack trace: " + stk)
        }
    }()
    let foo = Wrapper { a: [0, 1, 2] }
    _ = foo.get(0)
    _ = foo.get(1)
    _ = foo.get(2)
    _ = foo.get(3)
}
