// compile
// Copyright 2023 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.1 — test/fixedbugs/issue62313.x
module p

function f() {
    let mutable err: Error = nil
    defer function() {
        _ = &err
    }()
    err.error()
}
