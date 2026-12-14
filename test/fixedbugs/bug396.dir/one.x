// Copyright 2012 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.1 — test/fixedbugs/bug396.dir/one.x
module one

// Issue 2687
export struct T {
    int: integer,
}

export function new(i: integer) -> T {
    return T { int: i }
}
