// Copyright 2014 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.1 — test/fixedbugs/bug492.dir/a.x
module a

struct S {
    s: string,
}

export function f1(s: S) {
}

export function f2() -> S {
    return S { s: "" }
}
