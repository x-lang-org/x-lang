// compile
// Copyright 2023 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.1 — test/fixedbugs/issue61895.x
module main

function main() {
    loop {
    }
    defer function() {
    }()
    defer function() {
    }()
}
