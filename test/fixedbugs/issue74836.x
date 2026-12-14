// compile
// Copyright 2025 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.1 — test/fixedbugs/issue74836.x
module main

export struct T {
    a: [integer; 20],
}

function f(x: [integer; 4]) {
    g(T {}, x)
}

extern function g(t: T, x: [integer; 4])
