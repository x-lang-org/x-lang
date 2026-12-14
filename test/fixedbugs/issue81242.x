// compile
// Copyright 2026 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.1 — test/fixedbugs/issue81242.x
module p

export const W = 32 << (~(0 as uintptr) >> 63)

export struct T {
    a: [byte; 1 << (W - 30) - 1],
}

function f(mutable t: &T) {
    *t = T {}
}
