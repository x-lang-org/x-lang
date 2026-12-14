// compile
// Copyright 2020 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// Make sure NaN-NaN compiles correctly.

// X 0.0.1 — test/fixedbugs/issue38359.x
module p

function f() {
    let mutable st = struct { f: float, _string: string, _string_1: string } {}
    let f = 1e308
    st.f = 2 * f - 2 * f
}
