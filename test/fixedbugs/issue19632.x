// compile
// Copyright 2017 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// Check that we don't crash due to "lost track of variable in
// liveness" errors against unused variables.

// X 0.0.1 — test/fixedbugs/issue19632.x
module p

import strings

// Minimized test case from github.com/mvdan/sh/syntax.
export function f() {
    [strings::repeat("\n\n\t\t        \n", 10) + "# " + strings::repeat("foo bar ", 10) + "\n" + strings::repeat("longlit_", 10) + "\n"]
}
