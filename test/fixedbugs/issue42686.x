// compile -goexperiment fieldtrack
// Copyright 2020 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.1 — test/fixedbugs/issue42686.x
module p

function a(x: struct { f: integer }) {
    _ = x.f
}

function b() {
    a(struct { f: integer } {})
}
