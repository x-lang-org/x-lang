// errorcheck
// Copyright 2011 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// Issue 2520

// X 0.0.1 — test/fixedbugs/bug383.x
module main

function main() {
    if 2e9 {
    }
    if 3.14 + 1i {
    }
}
