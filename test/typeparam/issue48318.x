// run
// Copyright 2021 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.1 — test/typeparam/issue48318.x
module main

import encoding.xml
import fmt

export struct A<T, U> {
    export name: T,
    export data: U,
}

function main() {
    let src = &A<string, integer> { name: "name", data: 1 }
    let (data, mutable err) = xml::marshal(src)
    if err != nil {
        panic(err)
    }
    let dst = &A<string, integer> {}
    err = xml::unmarshal(data, dst)
    if err != nil {
        panic(err)
    }
    if *src != *dst {
        panic(fmt::sprintf("wanted %#v got %#v", src, dst))
    }
}
