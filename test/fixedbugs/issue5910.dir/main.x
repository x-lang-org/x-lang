// Copyright 2013 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.1 — test/fixedbugs/issue5910.dir/main.x
module main

import "./a"

function main() {
    let f = &a::Future::zero()
    f.result()
}
