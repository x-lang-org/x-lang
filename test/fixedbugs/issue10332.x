// run
// Copyright 2015 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// The PkgPath of unexported fields of types defined in package main was incorrectly ""

// X 0.0.1 — test/fixedbugs/issue10332.x
module main

import fmt
import reflect

struct Foo {
    bar: integer,
}

function main() {
    let pkgpath = reflect::value_of(Foo {}).type().field(0).pkg_path
    if pkgpath != "main" {
        fmt::printf("BUG: incorrect PkgPath: %v", pkgpath)
    }
}
