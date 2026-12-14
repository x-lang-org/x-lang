// errorcheck
// Copyright 2021 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.1 — test/fixedbugs/issue45804.x
module p

extern function g() -> integer

extern function h(_: integer)

let mutable b: boolean

function f() {
    let did = g()
    if not did and b {
        h(x)
    }
}
