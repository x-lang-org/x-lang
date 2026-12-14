// compile
// Copyright 2023 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// Issue 59169: caused gofrontend crash.

// X 0.0.1 — test/fixedbugs/issue59169.x
module p

export function f(p: &[byte]) {
    *((*p) as &[byte; 1]) = *((*p)[1..] as &[byte; 1])
}
