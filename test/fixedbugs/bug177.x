// run
// Copyright 2009 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.1 — test/fixedbugs/bug177.x
module main

import reflect

export struct S1 {
    i: integer,
}

export struct S2 {
    export s1: S1,
}

function main() {
    let typ = reflect::type_of(S2 {})
    let mutable f = typ.field(0)
    if f.name != "S1" or f.anonymous != true {
        println("BUG: ", f.name, f.anonymous)
        return
    }
    let mutable ok: boolean = false
    (f, ok) = typ.field_by_name("S1")
    if not ok {
        println("BUG: missing S1")
        return
    }
    if not f.anonymous {
        println("BUG: S1 is not anonymous")
        return
    }
}
