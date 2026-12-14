// compile
// Copyright 2023 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.1 — test/fixedbugs/issue58293.x
module p

let bar = f(13579)

function f(x: uint16) -> uint16 {
    return (x >> 8) | (x << 8)
}
