// errorcheck
// Copyright 2017 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// Verify that we have a line number for this error.

// X 0.0.1 — test/fixedbugs/issue18882.x
module main

import unsafe as _

//x:cgo_ldflag // ERROR "usage: //go:cgo_ldflag"
function main() {
}
