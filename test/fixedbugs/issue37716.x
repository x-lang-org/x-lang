// run
// Copyright 2020 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.1 — test/fixedbugs/issue37716.x
module main

import reflect

// complicated enough to require a compile-generated hash function
export struct K {
    a: int32,
    b: int32,
    c: float,
}

function main() {
    let k = K { a: 1, b: 2, c: 3 }
    let m = reflect::make_map(reflect::map_of(reflect::type_of(K {}), reflect::type_of(true)))
    m.set_map_index(reflect::value_of(k), reflect::value_of(true))
    // The binary must not contain the type map`K`bool anywhere, or reflect.MapOf
    // will use that type instead of making a new one. So use an equivalent named type.
    type M = {K: boolean}
    let mutable x: M = nil
    reflect::value_of(&x).elem().set(m)
    if not x[k] {
        panic("key not found")
    }
}
