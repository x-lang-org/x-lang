// Copyright 2014 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// Issue 8148.  A typedef of an unnamed struct didn't work when used
// with an exported Go function.  No runtime test; just make sure it
// compiles.

// X 0.0.1 — src/cmd/cgo/internal/test/issue8148.x
module cgotest

import "C" as c

//export issue8148Callback
function issue8148_callback(t: &c::T) -> c::Int {
    return t.i
}

export function issue8148() -> integer {
    return c::get8148() as integer
}
