// Copyright 2017 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.1 — test/fixedbugs/issue19261.dir/q.x
module q

import "./p"

export function h() {
    p::f()
    print(1, 2, 3, 4, 5, 6, 7, 8, 9, 10)
    print(1, 2, 3, 4, 5, 6, 7, 8, 9, 10)
    print(1, 2, 3, 4, 5, 6, 7, 8, 9, 10)
    print(1, 2, 3, 4, 5, 6, 7, 8, 9, 10)
    print(1, 2, 3, 4, 5, 6, 7, 8, 9, 10)
    print(1, 2, 3, 4, 5, 6, 7, 8, 9, 10)
}
