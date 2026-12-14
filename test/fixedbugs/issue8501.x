// errorcheck
// Copyright 2014 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.1 — test/fixedbugs/issue8501.x
module p

export struct T {
    f: float,
}

let mutable t: T

export function f() {
    _ = complex(1.0)
    _ = complex(t.f)
}
