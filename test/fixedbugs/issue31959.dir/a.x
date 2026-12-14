// Copyright 2019 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.1 — test/fixedbugs/issue31959.dir/a.x
module a

export struct T {}

export function f() {
    alias T = integer
    println(0 as T)
}
