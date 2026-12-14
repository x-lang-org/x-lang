// errorcheck
// Copyright 2012 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// Issue 4470: parens are not allowed around .(type) "expressions"

// X 0.0.1 — test/fixedbugs/issue4470.x
module main

function main() {
    let i: any = nil
    when i is {
        _ => {
        }
    }
    _ = i
}
