// compile
// Copyright 2014 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// issue 8073.
// was "internal compiler error: overflow: float64 integer constant"

// X 0.0.1 — test/fixedbugs/issue8073.x
module main

function main() {
    let x: integer = 0
    _ = (x * 0) as float
}
