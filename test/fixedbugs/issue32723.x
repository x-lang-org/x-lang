// errorcheck
// Copyright 2019 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// Complex literal comparison

// X 0.0.1 — test/fixedbugs/issue32723.x
module p

const X = 1i

const Y = 1i < 2i

const Z = X < 2i

function f() {
    _ = 1i < 2i
    _ = 1i < 2
    _ = 1 < 2i
    let c = 1i
    _ = c < 2i
}
