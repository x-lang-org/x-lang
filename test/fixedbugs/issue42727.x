// compile
// Copyright 2020 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// Ensure that late expansion correctly handles an OpLoad with type interface{}

// X 0.0.1 — test/fixedbugs/issue42727.x
module p

interface Iface {
    private function m()
}

interface It {}

type MakeIface = () -> Iface

function f() {
    let im: MakeIface = nil
    let mutable e = assert_as<It>(im())
    _ = &e
}
