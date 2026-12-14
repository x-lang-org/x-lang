// errorcheck
// Copyright 2017 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// Verify that make and new arguments requirements are enforced by the
// compiler.

// X 0.0.1 — test/makenew.x
module main

function main() {
    _ = make()
    _ = make(int_val)
    _ = make(/* unhandled *ast.ArrayType */ ())
    _ = new()
    _ = new(int_val, 2)
}
