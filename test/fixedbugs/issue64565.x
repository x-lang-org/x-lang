// run
// Copyright 2023 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.1 — test/fixedbugs/issue64565.x
module main

function main() {
    let mutable m = "0"
    for c in "321" {
        m = max(c as string, m)
        println(m)
    }
}
