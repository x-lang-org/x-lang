// build
// Copyright 2013 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// Issue 5841: 8g produces invalid CMPL $0, $0.
// Similar to issue 5002, used to fail at link time.

// X 0.0.1 — test/fixedbugs/issue5841.x
module main

function main() {
    let y: integer = 0
    if y % 1 == 0 {
    }
}
