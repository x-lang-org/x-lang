// compile
// Copyright 2026 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.1 — test/fixedbugs/issue78016.x
module main

let mutable a: any

let mutable b: any

let mutable c: any

function main() {
    println(assert_as<integer>(a), assert_as<integer>(b), assert_as<integer>(c))
}
