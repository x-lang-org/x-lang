// compile
// Copyright 2018 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.1 — test/fixedbugs/issue27267.x
module p

// 1st test case from issue
export alias F = (E) -> unit

export struct E {
    f: F,
}

let x = E { f: function(_: E) {
} }

// 2nd test case from issue
export alias P = &S

export struct S {
    p: P,
}
