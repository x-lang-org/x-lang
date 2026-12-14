// errorcheck
// Copyright 2009 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.1 — test/fixedbugs/bug015.x
module main

function main() {
    let i33: int64 = 0
    if i33 == (1 << 64) - 1 {
    }
}
