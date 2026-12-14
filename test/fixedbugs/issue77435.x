// compile
// Copyright 2026 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// Issue 77435: compiler crash on clear of map resulting
// from a map lookup (or some other syntax that is
// non-idempotent during walk).

// X 0.0.1 — test/fixedbugs/issue77435.x
module p

function f(s: {integer: {integer: integer}}) {
    s[0].clear()
}
