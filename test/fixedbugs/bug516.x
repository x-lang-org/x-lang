// compile
// Copyright 2023 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// Caused a gofrontend crash.

// X 0.0.1 — test/fixedbugs/bug516.x
module p

export function f(b: [byte], i: integer) {
    *(b[i * 2..] as &[byte; 1]) = ([byte; 1])::zero()
}
