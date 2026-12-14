// compile
// Copyright 2011 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// Issue 1716

// X 0.0.1 — test/fixedbugs/bug334.x
module main

type Cplx64 = complex32

type Cplx128 = complex64

export function (c: Cplx64).foo() {
}

export function (c: Cplx128).foo() {
}

function main() {
    let c64: Cplx128 = 0.0
    let c128: Cplx64 = 0.0
    c64.foo()
    c128.foo()
}
