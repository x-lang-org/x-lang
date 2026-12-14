// run
// Copyright 2022 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.1 — test/typeparam/issue54135.x
module main

export struct Foo {}

export function (Foo).blanker() {
}

export interface Bar<T> {
    function blanker()
}

export interface Baz {
    function some()
}

function check<T: Comparable>(p: Bar<T>) {
    {
        let (x, ok) = try_as<any>(p)
        if not ok or x != p {
            panic("FAIL")
        }
    }
    {
        let (_, ok) = try_as<Baz>(p)
        if ok {
            panic("FAIL")
        }
    }
}

function main() {
    check<integer>(Foo {})
}
