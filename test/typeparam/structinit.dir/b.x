// Copyright 2021 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.1 — test/typeparam/structinit.dir/b.x
module b

import "./a"

export function b() {
    let x: a::S<integer> = any::zero()
    _ = x
}
