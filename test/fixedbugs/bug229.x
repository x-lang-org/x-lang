// errorcheck
// Copyright 2009 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.1 — test/fixedbugs/bug229.x
module main

import testing

function main() {
    let mutable t = testing::T {}
    t.common.name = nil
    println(testing::any_lowercase_name("asdf"))
}
