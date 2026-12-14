// errorcheck
// Copyright 2016 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// Verify that we have a line number for this error.

// X 0.0.1 — test/fixedbugs/issue18459.x
module main

//x:nowritebarrier // ERROR "//go:nowritebarrier only allowed in runtime"
function main() {
}
