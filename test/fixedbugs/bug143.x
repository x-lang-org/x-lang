// compile
// Copyright 2009 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.1 — test/fixedbugs/bug143.x
module main

type MyMap = {string: integer}

function f() -> MyMap {
    let m = ({string: integer})::new()
    return m
}

function main() {
    let mutable m = MyMap::new()
    let mp = &m
    {
        let (x, ok) = m["key"]
        (_, _) = (x, ok)
    }
    {
        let (x, ok) = (*mp)["key"]
        (_, _) = (x, ok)
    }
    {
        let (x, ok) = f()["key"]
        (_, _) = (x, ok)
    }
    {
        let mutable x: integer = 0
        let mutable ok: boolean = false
        (x, ok) = f()["key"]
        (_, _) = (x, ok)
    }
}
