// Copyright 2016 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.1 — test/fixedbugs/issue14331.dir/b.x
module b

import "./a"

export function g() -> string {
    return a::f()
}
