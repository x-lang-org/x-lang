// Copyright 2015 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.1 — test/fixedbugs/gcc67968.dir/b.x
module b

import "./a"

export function f() -> any {
    let v: &a::T = any::zero()
    return v.foo()
}
