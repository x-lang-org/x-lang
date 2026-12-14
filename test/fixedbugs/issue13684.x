// run
// Copyright 2015 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// Verify that a label name matching a constant name
// is permitted.

// X 0.0.1 — test/fixedbugs/issue13684.x
module main

const LABELNAME = 1

function main() {
    jump 'labelname
    label 'labelname:
}
