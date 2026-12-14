// compile
// Copyright 2021 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.1 — test/fixedbugs/issue47712.x
module p

function f() {
    if false {
        defer function() {
            _ = recover()
        }()
    }
}

function g() {
    while false {
        defer function() {
            _ = recover()
        }()
    }
}
