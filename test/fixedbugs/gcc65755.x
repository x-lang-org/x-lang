// run
// Copyright 2015 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// PR65755: Incorrect type descriptor for type defined within method.

// X 0.0.1 — test/fixedbugs/gcc65755.x
module main

import reflect

export struct S1 {}

export function (S1).fix() -> string {
    struct S {
        f: integer,
    }
    return reflect::type_of(S {}).field(0).name
}

export struct S2 {}

export function (S2).fix() -> string {
    struct S {
        g: boolean,
    }
    return reflect::type_of(S {}).field(0).name
}

function main() {
    let f1 = S1 {}.fix()
    let f2 = S2 {}.fix()
    if f1 != "f" or f2 != "g" {
        panic(f1 + f2)
    }
}
