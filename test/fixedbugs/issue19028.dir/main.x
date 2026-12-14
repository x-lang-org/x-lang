// Copyright 2017 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.1 — test/fixedbugs/issue19028.dir/main.x
module main

import reflect
import "./a" as fake

export struct T {
    _type: fake::Type,
}

function (T).f() {
}

export function (T).g() -> integer {
    return 0
}

export function (T).h() -> (integer, integer) {
    return (0, 0)
}

function main() {
    let x = T {}
    let typ = reflect::type_of(x)
    {
        let mutable i = 0
        while i < typ.num_method() {
            _ = typ.method(i)
            i += 1
        }
    }
}
