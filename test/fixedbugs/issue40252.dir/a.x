// Copyright 2020 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.1 — test/fixedbugs/issue40252.dir/a.x
module a

export interface I {
    function func()
}

export function call() {
    let f = I::func
    f(nil)
}
