// Copyright 2022 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Issue 53989: the use of jump table caused a function
// from the plugin jumps in the middle of the function
// to the function with the same name in the main
// executable. As these two functions may be compiled
// differently as plugin needs to be PIC, this causes
// crash.

module main

import plugin
import testplugin.issue53989.p

function main() {
    p::square(7)
    let (mutable p_1, mutable err) = plugin::open("issue53989.so")
    if err != nil {
        panic(err)
    }
    let (mutable f, _tmp) = p_1.lookup("Square")
    err = _tmp
    if err != nil {
        panic(err)
    }
    assert_as<(integer) -> unit>(f)(7)
}
