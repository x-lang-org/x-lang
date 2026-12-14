// Copyright 2020 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.1 — test/fixedbugs/issue42284.dir/b.x
module b

import "./a"

function g() {
    let h = a::e()
    h.m()
    let i = a::f(a::t(0))
    i.m()
}
