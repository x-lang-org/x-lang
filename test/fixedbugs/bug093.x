// run
// Copyright 2009 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.1 — test/fixedbugs/bug093.x
module main

export struct S {}

export function (p: &S).m() {
}

export interface I {
    function m()
}

function main() {
    let p: &S = nil
    let i: I = p
    i.m()
}
