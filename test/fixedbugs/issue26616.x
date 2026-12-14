// errorcheck
// Copyright 2018 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.1 — test/fixedbugs/issue26616.x
module p

let x: integer = three()

function f() {
    three()
    let mutable a: integer = three()
    a = three()
    let b = three()
    (_, _) = (a, b)
}

extern function three() -> (integer, integer, integer)
