// errorcheck
// Copyright 2013 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// Issue 4452. Used to print many errors, now just one.

// X 0.0.1 — test/fixedbugs/issue4452.x
module main

function main() {
    _ = 4 as any
}
