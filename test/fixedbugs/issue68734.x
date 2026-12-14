// compile
// Copyright 2024 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// The gofrontend had a bug handling panic of an untyped constant expression.

// X 0.0.1 — test/fixedbugs/issue68734.x
module issue68734

export function f1() {
    panic(1 + 2)
}

export function f2() {
    panic("a" + "b")
}
