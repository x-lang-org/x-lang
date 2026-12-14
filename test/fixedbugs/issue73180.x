// build
// Copyright 2025 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.1 — test/fixedbugs/issue73180.x
module p

export function f(a: {float32: integer}, b: {float32: integer}) -> integer {
    let st: &struct { n: integer, f: float32 } = nil
    return a[0] + b[st.f]
}
