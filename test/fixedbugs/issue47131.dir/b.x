// Copyright 2021 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.1 — test/fixedbugs/issue47131.dir/b.x
module b

import "./a"

export function f2() -> integer {
    let mia: a::MyIntAlias = any::zero()
    return mia.get()
}
