// compile
// Copyright 2014 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// The gccgo compiler used to crash building a comparison between an
// interface and an empty struct literal.

// X 0.0.1 — test/fixedbugs/bug490.x
module p

export struct S {}

export function f(v: any) -> boolean {
    return v == S {}
}
