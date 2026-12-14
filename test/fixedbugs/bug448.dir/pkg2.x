// Copyright 2012 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// Issue 3843: inlining bug due to wrong receive operator precedence.

// X 0.0.1 — test/fixedbugs/bug448.dir/pkg2.x
module pkg2

import "./pkg1"

export function f() {
    pkg1::do()
}
