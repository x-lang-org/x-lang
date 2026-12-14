// Copyright 2020 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.1 — test/fixedbugs/issue35739.dir/b.x
module b

import "./a"

export function f(err: Error) -> boolean {
    return a::is_my_error(err)
}
