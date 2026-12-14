// errorcheck
// Copyright 2017 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.1 — test/fixedbugs/issue19323.x
module p

function g() {
}

function f() {
    g()[..]
}

function g2() -> ([byte], [byte]) {
    return (nil, nil)
}

function f2() {
    g2()[..]
}
