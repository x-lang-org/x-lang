// errorcheck
// Copyright 2014 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// issue 7150: array index out of bounds error off by one

// X 0.0.1 — test/fixedbugs/issue7150.x
module main

function main() {
    _ = ([integer; 0]) { 50 }
    _ = ([integer; 0]) { 0 }
    _ = ([integer; 0]) { 0, 0, 0, 0, 0, 25 }
    _ = ([integer; 10]) { 0, 0, 10, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 30 }
    _ = ([integer; 10]) { 0, 1, 0, 0, 0, 5, 0, 0, 0, 0, 0, 0, 12 }
}
