// Copyright 2022 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.1 — test/typeparam/issue50598.dir/a2.x
module a2

import "./a0"

export function new() -> integer {
    return a0::Builder<integer> {}.new1()
}
