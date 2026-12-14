// Copyright 2017 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.1 — test/fixedbugs/issue19699.dir/a.x
module a

export function f() {
    label 'l1:
    if false {
        jump 'l1
    }
}
