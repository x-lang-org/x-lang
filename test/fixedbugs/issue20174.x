// compile -c=2
// Copyright 2017 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// Issue 20174: failure to typecheck contents of *T in the frontend.

// X 0.0.1 — test/fixedbugs/issue20174.x
module p

function f() {
    _ = nil as &any
    wait race {
        _ = Channel<interface { function m() }>::new(1).receive() => {
        }
    }
}
