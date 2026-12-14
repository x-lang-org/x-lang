// errorcheck
// Copyright 2016 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// Verify that built-in types don't get printed with
// (empty) package qualification.

// X 0.0.1 — test/fixedbugs/issue14010.x
module main

function main() {
    true = false
    byte_val = 0
}
