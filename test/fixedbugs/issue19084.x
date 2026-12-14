// compile
// Copyright 2017 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// Issue 19084: SSA doesn't handle CONVNOP STRUCTLIT

// X 0.0.1 — test/fixedbugs/issue19084.x
module p

export struct T {
    a: integer,
    b: integer,
    c: integer,
    d: integer,
    e: integer,
    f: integer,
    g: integer,
    h: integer,
}

function f() {
    _ = T {} as T
}
