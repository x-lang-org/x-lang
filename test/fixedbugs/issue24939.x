// compile
// Copyright 2018 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.1 — test/fixedbugs/issue24939.x
module main

export interface T {
    function m(_: P)
}

export interface M {
    function f() -> P
}

export alias P = any

function main() {
}
