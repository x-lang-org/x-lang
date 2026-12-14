// compile
// Copyright 2017 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// Issue 22305: gccgo failed to compile this file.

// X 0.0.1 — test/fixedbugs/issue22305.x
module main

export let mutable f: () -> [() -> unit; 0]

let i = 2

export let b = f()[i]

function main() {
}
