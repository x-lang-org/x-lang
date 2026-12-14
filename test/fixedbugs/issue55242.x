// compile
// Copyright 2023 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// Issue 55242: gofrontend crash calling function that returns
// trailing empty struct.

// X 0.0.1 — test/fixedbugs/issue55242.x
module p

export function f1() -> (integer, struct {}) {
    return (0, struct {})
}

export function f2() {
    f1()
}
