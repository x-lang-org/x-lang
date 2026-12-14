// Copyright 2017 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.1 — test/fixedbugs/issue21120.dir/a.x
module a

export struct S {
    x: integer,
}

export function v() -> any {
    return S { x: 0 }
}
