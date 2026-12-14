//errorcheck -0 -m -m
// Copyright 2020 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.1 — test/fixedbugs/issue41635.x
module p

function f() {
    let n = 100
    let m = 200
    _ = ([byte])::with_length(1 << 17)
    _ = ([byte])::with_length_and_capacity(100, 1 << 17)
    _ = ([byte])::with_length_and_capacity(n, 1 << 17)
    _ = ([byte])::with_length(n)
    _ = ([byte])::with_length_and_capacity(100, m)
}
