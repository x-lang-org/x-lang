// compile
// Copyright 2015 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// Issue 10654: Failure to use generated temps
// for function calls etc. in boolean codegen.

// X 0.0.1 — test/fixedbugs/issue10654.x
module main

let mutable s: string

function main() {
    if (s == "this") != (s == "that") {
    }
}
