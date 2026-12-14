// Copyright 2016 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.1 — test/fixedbugs/issue16616.dir/issue16616.x
module main

import reflect
import "./a" as _
import "./b"

export let mutable v: struct { i: integer }

function main() {
    {
        let got = reflect::value_of(b::v).type().field(0).pkg_path
        if got != "b" {
            panic("PkgPath=" + got + " for first field of b.V, want \"b\"")
        }
    }
    {
        let got = reflect::value_of(v).type().field(0).pkg_path
        if got != "main" {
            panic("PkgPath=" + got + " for first field of V, want \"main\"")
        }
    }
    {
        let got = reflect::value_of(b::u).type().field(0).pkg_path
        if got != "b" {
            panic("PkgPath=" + got + " for first field of b.U, want \"b\"")
        }
    }
}
