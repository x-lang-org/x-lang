// compile
// Copyright 2018 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// Make sure we don't dead code eliminate a label.

// X 0.0.1 — test/fixedbugs/issue28616.x
module p

let mutable i: integer

function f() {
    if true {
        if i == 1 {
            jump 'label
        }
        return
    }
    label 'label:
}
