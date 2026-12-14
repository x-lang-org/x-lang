// errorcheck
// Copyright 2014 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// Issue 7214: No duplicate key error for maps with interface{} key type

// X 0.0.1 — test/fixedbugs/issue7214.x
module p

export type S = string

export interface I {
    private function f()
}

export type N = integer

function (N).f() {
}
