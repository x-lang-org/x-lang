// run
// Copyright 2010 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// Used to call wrong methods; issue 1290.

// X 0.0.1 — test/fixedbugs/bug314.x
module main

export struct S {}

function (S).a() -> integer {
    return 0
}

function (S).b() -> integer {
    return 1
}

function main() {
    let i: interface { private function b() -> integer; private function a() -> integer } = S {}
    if i.a() != 0 {
        panic("wrong method called")
    }
    if i.b() != 1 {
        panic("wrong method called")
    }
}
