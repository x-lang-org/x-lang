// compile
// Copyright 2018 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.1 — test/fixedbugs/issue23414.x
module p

let mutable x: struct {}

function f() -> boolean {
    return x == x and x == x
}
