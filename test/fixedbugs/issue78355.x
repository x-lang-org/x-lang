// errorcheck
// Copyright 2026 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
//x:build amd64 || arm64
// Issue 78355: map element or key type too large should not cause ICE.

// X 0.0.1 — test/fixedbugs/issue78355.x
module p

export type T = [byte; 1 << 31]

export function f(m: {integer: T}) {
    _ = m[0]
}
