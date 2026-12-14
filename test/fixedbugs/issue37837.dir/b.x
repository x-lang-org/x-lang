// Copyright 2020 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.1 — test/fixedbugs/issue37837.dir/b.x
module main

import "./a"

function main() {
    check(0, a::f(nil))
    check(1, a::f(0))
    check(2, a::f(0.0))
    check(3, a::f(""))
    _ = assert_as<&any>(a::g(nil))
    _ = assert_as<&integer>(a::g(1))
    _ = assert_as<&float>(a::g(2.0))
    _ = assert_as<string>(*assert_as<&any>(a::g("")))
    _ = assert_as<[byte]>(*assert_as<&any>(a::g(nil as [byte])))
    _ = assert_as<boolean>(*assert_as<&any>(a::g(true)))
}

//x:noinline
function check(want: integer, got: integer) {
    if want != got {
        println("want", want, "but got", got)
    }
}
