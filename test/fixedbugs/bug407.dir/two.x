// Copyright 2012 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// Use the functions in one.go so that the inlined
// forms get type-checked.

// X 0.0.1 — test/fixedbugs/bug407.dir/two.x
module two

import "./one"

function use() {
    let r: one::T = any::zero()
    r.f()
}
