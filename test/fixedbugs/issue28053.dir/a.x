// Copyright 2026 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.1 — test/fixedbugs/issue28053.dir/a.x
module p

export struct S {
    export exported: integer,
    unexported: integer,
}
