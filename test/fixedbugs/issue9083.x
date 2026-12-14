// errorcheck
// Copyright 2014 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// Issue 9083: map/chan error messages show non-explicit capacity.

// X 0.0.1 — test/fixedbugs/issue9083.x
module main

// untyped constant
const ZERO = 0

function main() {
    let mutable x: integer = 0
    _ = x
    x = ({integer: integer})::new()
    x = ({integer: integer})::with_capacity(0)
    x = ({integer: integer})::with_capacity(ZERO)
    x = Channel<integer>::new()
    x = Channel<integer>::new(0)
    x = Channel<integer>::new(ZERO)
}
