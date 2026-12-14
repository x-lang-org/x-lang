// compile
// Copyright 2011 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// Issue 2576

// X 0.0.1 — test/fixedbugs/bug391.x
module bug

export struct T {
    a: integer,
}

function f(t: T) {
    {
        (_, _) = (t.a, t.a)
        when {
        }
    }
}
