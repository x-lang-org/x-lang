// errorcheck
// Copyright 2015 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// Verify that error message regarding := appears on
// correct line (and not on the line of the 2nd :=).

// X 0.0.1 — test/fixedbugs/issue13415.x
module p

function f() {
    wait race {
        let mutable x: integer = 0 => {
        }
    }
}
