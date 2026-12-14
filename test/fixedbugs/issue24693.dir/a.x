// Copyright 2018 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.1 — test/fixedbugs/issue24693.dir/a.x
module a

export struct T {}

function (T).m() {
    println("FAIL")
}

export interface I {
    private function m()
}
