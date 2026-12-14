// build
// Copyright 2013 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// Issue 5002: 8g produces invalid CMPL $0, $0.
// Used to fail at link time.

// X 0.0.1 — test/fixedbugs/issue5002.x
module main

function main() {
    let y: int64 = 0
    if y % 1 == 0 {
    }
}
