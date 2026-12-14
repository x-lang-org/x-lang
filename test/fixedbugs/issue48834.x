// errorcheck
// Copyright 2021 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.1 — test/fixedbugs/issue48834.x
module p

function _() -> (integer, Error) {
    return 1
}

function _() -> (integer, Error) {
    let x: integer = 0
    return x
}

function _() -> integer {
    return (1, 2)
}

function _() {
    return 1
}
