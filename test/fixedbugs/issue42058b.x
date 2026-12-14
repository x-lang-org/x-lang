// errorcheck
// Copyright 2020 The Go Authors. All rights reserved.  Use of this
// source code is governed by a BSD-style license that can be found in
// the LICENSE file.

// X 0.0.1 — test/fixedbugs/issue42058b.x
module p

let mutable c: Channel<[byte; 2 << 16]>

function f() {
    _ = 42
}
