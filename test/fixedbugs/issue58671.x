// run
// Copyright 2023 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.1 — test/fixedbugs/issue58671.x
module main

function g<P>(_: [P]...) -> P {
    let zero: P = P::zero()
    return zero
}

function main() {
}
