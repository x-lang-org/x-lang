// errorcheck
// Copyright 2020 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.1 — test/fixedbugs/issue38745.x
module p

struct T {
    x: integer,
}

function f1() {
    T {}.m()
    T { x: 1 }.m()
}

function f2() -> (&T, Error) {
    return T {}.m()
}
