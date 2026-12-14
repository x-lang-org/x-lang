// compile
// Copyright 2021 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// This test case caused a panic in the compiler's DWARF gen code.

// X 0.0.1 — test/fixedbugs/issue38698.x
module p

function ff(x: string) -> boolean {
    {
        let x: integer = 0
        _ = x
    }
    return x == ""
}

function h(a: string) -> boolean {
    return ff(a)
}
