// compile
// Copyright 2026 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.1 — test/fixedbugs/issue77815.x
module p

export struct S {
    a: [struct {}; 4],
    f: Channel<integer>,
}

function f(mutable p: &S) {
    let s = S {}
    *p = s
}
