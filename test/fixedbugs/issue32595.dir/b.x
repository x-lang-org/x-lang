// Copyright 2019 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.1 — test/fixedbugs/issue32595.dir/b.x
module b

import reflect

export function b() {
    let t1 = reflect::type_of(([byte; 0])::zero())
    let t2 = reflect::type_of(&([byte; 0])::zero()).elem()
    if t1 != t2 {
        panic("[0]byte types do not match")
    }
}
