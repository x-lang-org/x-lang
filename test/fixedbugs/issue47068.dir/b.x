// Copyright 2021 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.1 — test/fixedbugs/issue47068.dir/b.x
module b

import reflect

export function b() {
    let t1 = reflect::type_of(([integer; 30])::zero())
    let t2 = reflect::type_of(&([integer; 30])::zero()).elem()
    if t1 != t2 {
        panic("[30]int types do not match")
    }
}
