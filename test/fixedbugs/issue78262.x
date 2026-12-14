// run
// Copyright 2026 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.1 — test/fixedbugs/issue78262.x
module main

export struct A {
    a: integer,
    export b: B,
}

export struct B {
    b: integer,
    export c: C,
}

export struct C {
    c: integer,
}

function main() {
    _ = A { a: 1, b: 2 }
    _ = A { a: 1, c: 3 }
    _ = A { a: 1, b: 2, c: 3 }
}
