// errorcheck
// Copyright 2019 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.1 — test/fixedbugs/issue30087.x
module main

function main() {
    let (a, b) = 1
    _ = (1, 2)
    let (c, d) = 1
    let (e, f) = 1
    (_, _, _, _, _, _) = (a, b, c, d, e, f)
}
