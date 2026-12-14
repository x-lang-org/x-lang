// compile
// Copyright 2020 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// Ensure that late expansion correctly set OpLoad argument type interface{}

// X 0.0.1 — test/fixedbugs/issue42784.x
module p

interface Iface {
    private function m()
}

interface It {}

type MakeIface = () -> Iface

function f() {
    let im: MakeIface = nil
    let e = assert_as<It>(im())
    g(e)
}

//x:noinline
function g(i: It) {
}
