// compile
// Copyright 2014 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// PR61248: Transformations to recover calls made them fail typechecking in gccgo.

// X 0.0.1 — test/fixedbugs/gcc61248.x
module main

function main() {
    let f: (integer, any) -> unit = nil
    concurrently { f(0, recover()) }
}
