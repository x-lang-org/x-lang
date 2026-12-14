// run -gcflags=all=-d=checkptr
//x:build cgo
// Copyright 2019 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.1 — test/fixedbugs/issue34968.x
module main

import "C" as c

function main() {
    c::malloc(100)
}
