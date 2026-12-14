// Copyright 2012 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.1 — test/fixedbugs/bug415.dir/p.x
module p

export struct A {
    s: struct { int: integer },
}

function (mutable a: &A).f() {
    a.s = struct { int: integer } { int: 0 }
}
