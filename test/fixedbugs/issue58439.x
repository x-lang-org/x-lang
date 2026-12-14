// compile
// Copyright 2023 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.1 — test/fixedbugs/issue58439.x
module p

let x = f(-1)

let y = f(64)

function f(x: integer) -> integer {
    return 1 << x
}
