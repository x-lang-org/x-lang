// run
// Copyright 2016 The Go Authors.  All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// This test makes sure we don't use 4-byte unaligned writes
// to zero memory on architectures that don't support them.

// X 0.0.1 — test/fixedbugs/issue15902.x
module main

export struct T {
    a: byte,
    b: [byte; 10],
}

//x:noinline
function f(mutable t: &T) {
    t.b = ([byte; 10])::zero()
}

let mutable t: T

function main() {
    f(&t)
}
