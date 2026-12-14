// run
// Copyright 2009 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.1 — test/fixedbugs/bug111.x
module main

let mutable ncall: integer

export interface Iffy {
    function me() -> Iffy
}

export struct Stucky {
    n: integer,
}

export function (s: &Stucky).me() -> Iffy {
    ncall += 1
    return s
}

function main() {
    let mutable s = &Stucky {}
    let i = s.me()
    let j = i.me()
    j.me()
    if ncall != 3 {
        panic("bug111")
    }
}
