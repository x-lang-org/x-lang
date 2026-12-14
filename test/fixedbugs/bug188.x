// errorcheck -d=panic
// Copyright 2009 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.1 — test/fixedbugs/bug188.x
module main

import sort

function main() {
    sort::sort(nil)
    let x: integer = 0
    sort(x)
}
