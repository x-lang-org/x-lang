// errorcheck
// Copyright 2015 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// Issue 11362: prints empty canonical import path

// X 0.0.1 — test/fixedbugs/issue11362.x
module main

import unicode..utf8 as _

function main() {
}
