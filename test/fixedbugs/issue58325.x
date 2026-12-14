// compile
// Copyright 2023 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.1 — test/fixedbugs/issue58325.x
module p

export struct S1 {
    s2: S2,
}

export struct S2 {}

export function (S2).make() -> S2 {
    return S2 {}
}

export function (S1).make() -> S1 {
    return S1 { s2: S2 {}.make() }
}
