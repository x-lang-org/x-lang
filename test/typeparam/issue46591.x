// run
// Copyright 2021 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.1 — test/typeparam/issue46591.x
module main

export struct T<_> {}

let m = { T<struct { int: integer }> {}: 0, T<struct { int: integer }> {}: 0 }

function main() {
    if m.length() != 2 {
        panic(m.length())
    }
}
