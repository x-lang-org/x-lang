// Copyright 2019 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.1 — test/fixedbugs/issue29610.dir/b.x
module b

import "./a"

export struct S {
    export i: a::I,
}

export let mutable v: a::I

function init() {
    v = S {}
}
