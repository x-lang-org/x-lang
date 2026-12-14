// compile
// Copyright 2021 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// Issue 44383: gofrontend internal compiler error

// X 0.0.1 — test/fixedbugs/issue44383.x
module main

function main() {
    let b1: byte = 0
    let b2: byte = 0
    let f = function() -> integer {
        let m: {byte: integer} = nil
        return m[b1 / b2]
    }
    f()
}
