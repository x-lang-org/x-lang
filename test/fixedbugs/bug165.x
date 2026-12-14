// errorcheck
// Copyright 2009 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.1 — test/fixedbugs/bug165.x
module main

export interface I {
    private function m(_: {I: boolean})
}

export struct S {
    m: {S: boolean},
}
