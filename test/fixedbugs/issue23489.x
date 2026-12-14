// run
// Copyright 2017 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// Caused gccgo to issue a spurious compilation error.

// X 0.0.1 — test/fixedbugs/issue23489.x
module main

export struct T {}

export function (&T).foo() {
}

export alias P = &T

function main() {
    let mutable p: P = nil
    p.foo()
}
