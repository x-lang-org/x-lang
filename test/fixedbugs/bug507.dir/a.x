// Copyright 2020 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.1 — test/fixedbugs/bug507.dir/a.x
module a

export interface I {
    function m()
}

export struct S {
    export i: I,
}
