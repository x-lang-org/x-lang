// compile
// Copyright 2014 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// PR61273: gccgo failed to compile a SendStmt in the PostStmt of a ForClause
// that involved predefined constants.

// X 0.0.1 — test/fixedbugs/gcc61273.x
module main

function main() {
    let c = Channel<boolean>::new(1)
    while false {
        c.send(false)
    }
}
