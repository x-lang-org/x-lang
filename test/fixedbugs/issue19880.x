// errorcheck
// Copyright 2017 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.1 — test/fixedbugs/issue19880.x
module p

export struct T {
    f: [integer; 1],
}

function a() {
    _ = t
}

function b() {
    let v: [integer; T {}.f.length()] = ([integer; 1])::zero()
    _ = v
}
