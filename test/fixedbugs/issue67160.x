// run
// Copyright 2024 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// Test to make sure that we don't try using larger loads for
// generated equality functions on architectures that can't do
// unaligned loads.

// X 0.0.1 — test/fixedbugs/issue67160.x
module main

// T has a big field that wants to be compared with larger loads/stores.
// T is "special" because of the unnamed field, so it needs a generated equality function.
// T is an odd number of bytes in size and has alignment 1.
export struct T {
    src: [byte; 8],
    _byte: byte,
}

// U contains 8 copies of T, each at a different %8 alignment.
export type U = [T; 8]

//x:noinline
function f(x: &U, y: &U) -> boolean {
    return *x == *y
}

function main() {
    let mutable a: U = U::zero()
    _ = f(&a, &a)
}
