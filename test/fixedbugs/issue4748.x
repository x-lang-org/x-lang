// run
// Copyright 2013 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// Issue 4748.
// This program used to complain because inlining created two exit labels.

// X 0.0.1 — test/fixedbugs/issue4748.x
module main

function jump() {
    jump 'exit
    label 'exit:
    return
}

function main() {
    jump()
    jump()
}
