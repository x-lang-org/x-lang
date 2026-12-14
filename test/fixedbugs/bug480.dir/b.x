// Copyright 2013 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.1 — test/fixedbugs/bug480.dir/b.x
module b

import "./a"

let mutable t: a::T

export function f() -> Error {
    return a::U {}
}
