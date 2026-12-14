// compile
// Copyright 2017 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// The gccgo compiler crashed while compiling a function that returned
// multiple zero-sized structs.
// https://gcc.gnu.org/PR80226.

// X 0.0.1 — test/fixedbugs/gcc80226.x
module p

export struct S {}

export function f() -> (S, S) {
    return (S {}, S {})
}
