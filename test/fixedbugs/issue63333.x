// errorcheck -goexperiment fieldtrack
// Copyright 2023 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.1 — test/fixedbugs/issue63333.x
module p

function f(_: interface { private function m() }) {
}

function g() {
    f(&T {})
}

export struct T {}

//x:nointerface
function (&T).m() {
}
