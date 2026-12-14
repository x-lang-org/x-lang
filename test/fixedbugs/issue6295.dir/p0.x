// Copyright 2013 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.1 — test/fixedbugs/issue6295.dir/p0.x
module p0

export interface T0 {
    private function m0()
}

export struct S0 {}

function (S0).m0() {
}
