// errorcheck
// Copyright 2016 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.1 — test/fixedbugs/issue15055.x
module main

function main() {
    type Name = string
    _ = /* unhandled *ast.ArrayType */ ()("abc", "def", 12)
    _ = string_val("a", "b", nil)
    _ = /* unhandled *ast.ArrayType */ ()()
    _ = string_val()
    _ = *int_val()
    _ = (*int_val)()
    _ = name("a", 1, 3.3)
    _ = /* unhandled *ast.MapType */ ()(nil, nil)
}
