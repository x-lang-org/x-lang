// errorcheck
// Copyright 2009 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.1 — test/fixedbugs/bug035.x
module main

function f9(a: integer) -> (integer, float) {
    let mutable i: integer = 0
    let mutable f: float = 0.0
    i = 9
    f = 9 as float
    return (i, f)
}
