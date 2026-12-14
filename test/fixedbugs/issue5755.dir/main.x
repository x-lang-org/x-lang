// Copyright 2013 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.1 — test/fixedbugs/issue5755.dir/main.x
module main

import "./a"

function main() {
    a::test1("frumious")
    a::test2("frumious")
    a::test3("frumious")
    a::test4("frumious")
    a::test5(nil)
    a::test6(nil)
    a::test7(nil)
    a::test8(nil)
    a::test9(0)
    a::test_bar()
    a::is_baz(nil)
}
