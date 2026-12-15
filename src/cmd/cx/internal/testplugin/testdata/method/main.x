// Copyright 2020 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Issue 42579: methods of symbols exported from plugin must be live.

module main

import plugin
import reflect

function main() {
    let (mutable p, mutable err) = plugin::open("plugin.so")
    if err != nil {
        panic(err)
    }
    let (mutable x_1, _tmp) = p.lookup("X")
    err = _tmp
    if err != nil {
        panic(err)
    }
    reflect::value_of(x_1).elem().method_by_name("M").call(nil)
}
