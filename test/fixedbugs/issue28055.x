// compile
// Copyright 2018 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// Make sure VARDEF can be a top-level statement.

// X 0.0.1 — test/fixedbugs/issue28055.x
module p

function f() {
    let s: string = ""
    let as: [string] = nil
    when false and s + "a" + as[0] + s + as[0] + s == "" is {
    }
}
