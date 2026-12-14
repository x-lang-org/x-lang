// errorcheck
// Copyright 2017 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.1 — test/fixedbugs/issue19610.x
module main

function main() {
    loop {
        _ = x
        break
        let mutable x = 1
    }
}
