// errorcheck
// Copyright 2011 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// Issue 1606.

// X 0.0.1 — test/fixedbugs/bug340.x
module main

function main() {
    let mutable x: any = nil
    when x is {
        integer as t => {
            t.x = 1
            x.x = 1
        }
    }
}
