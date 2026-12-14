// compile
// Copyright 2017 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// Make sure SSA->assembly pass can handle SP as an index register.

// X 0.0.1 — test/fixedbugs/issue22429.x
module p

export struct T {
    a: float32,
    b: float32,
    c: float32,
    d: float32,
}

function f(a: &[T; 8], i: integer, j: integer, k: integer) -> float32 {
    let b = *a
    return b[i].a + b[j].b + b[k].c
}
