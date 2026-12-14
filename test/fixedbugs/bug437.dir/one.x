// Copyright 2012 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.1 — test/fixedbugs/bug437.dir/one.x
module one

export interface I1 {
    private function f()
}

export struct S1 {}

function (s: S1).f() {
}

export function f1(i1: I1) {
}
