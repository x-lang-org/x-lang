// run
// Copyright 2022 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// The Go 1.18 frontend failed to disambiguate instantiations of
// different, locally defined generic types with the same name.
//
// The unified frontend also exposed the scope-disambiguation mangling
// to end users in reflect data.

// X 0.0.1 — test/typeparam/issue54456.x
module main

import reflect

function one() -> any {
    type T<_> = integer
    return 0 as T<integer>
}

function two() -> any {
    type T<_> = integer
    return 0 as T<integer>
}

function main() {
    let p = one()
    let q = two()
    if p == q {
        panic("bad type identity")
    }
    for x in [p, q] {
        {
            let name = reflect::type_of(x).string()
            if name != "main.T[int]" {
                panic(name)
            }
        }
    }
}
