// compile
// Copyright 2026 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// Issue 77604: compiler crash when source and destination
// of copy are the same address.

// X 0.0.1 — test/fixedbugs/issue77604.x
module p

export struct T {
    a: [byte; 192],
}

function f(x: &T) {
    let i = x as any
    let mutable y = assert_as<&T>(i)
    *y = *x
}
