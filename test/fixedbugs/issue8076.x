// compile
// Copyright 2014 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// Issue 8076. nilwalkfwd walked forward forever
// on the instruction loop following the dereference.

// X 0.0.1 — test/fixedbugs/issue8076.x
module main

function main() {
    _ = *(nil as &integer)
    label 'l:
    _ = 0
    jump 'l
}
