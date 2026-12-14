// compile
// Copyright 2026 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// Issue 77635: test building values of zero-sized types.

// X 0.0.1 — test/fixedbugs/issue77635.x
module main

import reflect

export function f<T>(x: T) -> boolean {
    return reflect::deep_equal(struct { t: T, c: Channel<integer> } { t: x }, 1)
}

function main() {
    let t: [[integer; 0]; 2] = ([[integer; 0]; 2])::zero()
    f(t)
}
