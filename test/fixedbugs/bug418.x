// errorcheck
// Copyright 2012 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// Issue 3044.
// Multiple valued expressions in return lists.

// X 0.0.1 — test/fixedbugs/bug418.x
module p

import unsafe as _

//x:linkname two main.Two
export extern function two() -> (integer, integer)

//x:linkname f main.F
// f used to compile.
export function f() -> (any, integer) {
    return (two(), 0)
}

//x:linkname recursive main.Recursive
// recursive used to trigger an internal compiler error.
export function recursive() -> (any, integer) {
    return (recursive(), 0)
}
