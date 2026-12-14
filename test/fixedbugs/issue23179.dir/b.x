// Copyright 2017 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.1 — test/fixedbugs/issue23179.dir/b.x
module b

import "./a"

export function g(x: integer) -> integer {
    return a::f(x, 1, false, a::Large {})
}
