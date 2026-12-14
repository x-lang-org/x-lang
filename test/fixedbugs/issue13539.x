// errorcheck
// Copyright 2015 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// Verify that a label named like a package is recognized
// as a label rather than a package and that the package
// remains unused.

// X 0.0.1 — test/fixedbugs/issue13539.x
module main

function main() {
    label 'math:
    loop {
        break 'math
    }
}
