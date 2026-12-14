// compile
// Copyright 2025 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.1 — test/fixedbugs/issue73309.x
module main

export struct B<T> {
    a: A<T>,
}

export alias A<T> = (B<T>) -> boolean

function main() {
    let s: A<integer> = nil
    println(s)
}
