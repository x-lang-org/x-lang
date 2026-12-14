// errorcheck
// Copyright 2009 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// Test that incorrect uses of the blank identifier are caught.
// Does not compile.

// X 0.0.1 — test/blank1.x
module _

let mutable t: struct { _integer: integer }

function (x: integer)._() {
    println(x)
}

export struct T {
    _pad0: [integer],
}

function main() {
    _()
    let x = _ + 1
    _ = x
    _ = t._
    let v1 = T {}
    let v2 = T {}
    _ = v1 == v2
}
